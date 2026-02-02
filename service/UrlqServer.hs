{-# LANGUAGE DataKinds #-}
{-# LANGUAGE DeriveAnyClass #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE TypeOperators #-}

module UrlqServer
    ( IngestPayload (..)
    , StatusResponse (..)
    , api
    , defaultHostString
    , defaultPort
    , app
    , runServer
    )
where

import Control.Exception (IOException, try)
import Control.Monad.IO.Class (liftIO)
import Data.Aeson (FromJSON (..), ToJSON, encode, object, (.=), (.:?), withObject)
import Data.String (fromString)
import qualified Data.Text as T
import GHC.Generics (Generic)
import Network.HTTP.Types (hCacheControl)
import Network.URI (URIAuth (..), parseURI)
import Network.Wai (Middleware, mapResponseHeaders)
import Network.Wai.Handler.Warp (HostPreference, defaultSettings, runSettings, setHost, setPort)
import Network.Wai.Middleware.RequestLogger (logStdout)
import Servant
import System.IO (Handle)
import System.Process (ProcessHandle, createProcess, getPid, proc)

newtype IngestPayload = IngestPayload {urls :: [T.Text]}
    deriving (Generic, Show)

instance FromJSON IngestPayload where
    parseJSON = withObject "IngestPayload" $ \obj -> do
        mUrls <- obj .:? "urls"
        mUrl <- obj .:? "url"
        case (mUrls, mUrl) of
            (Just payloadUrls, _) -> pure (IngestPayload payloadUrls)
            (Nothing, Just payloadUrl) -> pure (IngestPayload [payloadUrl])
            _ -> fail "missing url(s)"

newtype StatusResponse = StatusResponse
    {status :: T.Text}
    deriving (Generic)

instance ToJSON StatusResponse

api :: Proxy API
api = Proxy

type API =
    "ingest" :> ReqBody '[JSON] IngestPayload :> Post '[JSON] StatusResponse
        :<|> "ingest" :> Verb 'OPTIONS 204 '[JSON] NoContent

defaultHostString :: String
defaultHostString = "127.0.0.1"

defaultHost :: HostPreference
defaultHost = fromString defaultHostString

defaultPort :: Int
defaultPort = 17845

ytdlpCommand :: [String]
ytdlpCommand = ["yt-dlp", "--cookies-from-browser", "firefox"]

runServer :: IO ()
runServer = do
    let settings = setHost defaultHost $ setPort defaultPort defaultSettings
    putStrLn ("listening on http://" <> defaultHostString <> ":" <> show defaultPort <> "/ingest")
    runSettings settings (logStdout (app spawnYtdlp))

app :: ([T.Text] -> IO Bool) -> Application
app spawn = noStore (serve api (server spawn))

server :: ([T.Text] -> IO Bool) -> Server API
server spawn = ingestHandler spawn :<|> optionsHandler

optionsHandler :: Handler NoContent
optionsHandler = liftIO (putStrLn "OPTIONS /ingest 204") >> pure NoContent

ingestHandler :: ([T.Text] -> IO Bool) -> IngestPayload -> Handler StatusResponse
ingestHandler spawn payload = do
    let rawUrls = map T.strip (urls payload)
        nonEmptyUrls = filter (not . T.null) rawUrls
        validUrls = filter validUrl nonEmptyUrls
        invalidCount = length nonEmptyUrls - length validUrls
    if null nonEmptyUrls
        then do
            liftIO $ putStrLn "POST /ingest 400 missing_url"
            throwJson err400 "missing_url"
        else
            if null validUrls
                then do
                    liftIO $
                        putStrLn
                            ( "POST /ingest 400 invalid_url count="
                                <> show (length nonEmptyUrls)
                            )
                    throwJson err400 "invalid_url"
                else do
                    ok <- liftIO (spawn validUrls)
                    if ok
                        then do
                            liftIO $
                                putStrLn
                                    ( "POST /ingest 200 count="
                                        <> show (length validUrls)
                                        <> " invalid="
                                        <> show invalidCount
                                    )
                            pure (StatusResponse "ok")
                        else do
                            liftIO $
                                putStrLn
                                    ( "POST /ingest 500 count="
                                        <> show (length validUrls)
                                        <> " invalid="
                                        <> show invalidCount
                                    )
                            throwJson err500 "yt_dlp_failed"

spawnYtdlp :: [T.Text] -> IO Bool
spawnYtdlp rawUrls = do
    let args = ytdlpCommand <> map T.unpack rawUrls
    case args of
        [] -> do
            putStrLn "yt-dlp failed (missing command)"
            pure False
        (cmd : rest) -> do
            result <-
                try (createProcess (proc cmd rest)) ::
                    IO
                        (Either IOException (Maybe Handle, Maybe Handle, Maybe Handle, ProcessHandle))
            case result of
                Left err -> do
                    putStrLn ("yt-dlp failed (" <> show err <> ")")
                    pure False
                Right (_, _, _, processHandle) -> do
                    mpid <- getPid processHandle
                    case mpid of
                        Nothing -> putStrLn ("yt-dlp started count=" <> show (length rawUrls))
                        Just pid ->
                            putStrLn
                                ( "yt-dlp started pid="
                                    <> show pid
                                    <> " count="
                                    <> show (length rawUrls)
                                )
                    pure True

validUrl :: T.Text -> Bool
validUrl rawUrl =
    case parseURI (T.unpack rawUrl) of
        Nothing -> False
        Just uri ->
            let scheme = uriScheme uri
                host = T.toLower . T.pack $ uriRegNameFrom uri
                path = T.pack (uriPath uri)
                query = uriQuery uri
             in (scheme == "http:" || scheme == "https:")
                    && isAllowedHost host
                    && isAllowedPath host path query

uriRegNameFrom :: URI -> String
uriRegNameFrom uri =
    case uriAuthority uri of
        Nothing -> ""
        Just auth -> uriRegName auth

isAllowedHost :: T.Text -> Bool
isAllowedHost host =
    host == "youtube.com"
        || T.isSuffixOf ".youtube.com" host
        || host == "youtu.be"

isAllowedPath :: T.Text -> T.Text -> String -> Bool
isAllowedPath host path query
    | host == "youtu.be" = T.length path > 1
    | host == "youtube.com" || T.isSuffixOf ".youtube.com" host =
        (path == "/watch" && hasQueryParam query "v") || isShortsPath path
    | otherwise = False

isShortsPath :: T.Text -> Bool
isShortsPath path =
    case T.stripPrefix "/shorts/" path of
        Nothing -> False
        Just rest -> not (T.null rest)

hasQueryParam :: String -> T.Text -> Bool
hasQueryParam query key =
    let raw = T.dropWhile (== '?') (T.pack query)
        parts = filter (not . T.null) (T.splitOn "&" raw)
        hasKey part =
            case T.splitOn "=" part of
                (k : v : _) -> k == key && not (T.null v)
                [k] -> k == key && False
                _ -> False
     in any hasKey parts

throwJson :: ServerError -> T.Text -> Handler a
throwJson base msg =
    throwError
        base
            { errBody = encode (object ["error" .= msg])
            , errHeaders = [("Content-Type", "application/json")]
            }

noStore :: Middleware
noStore inner request sendResponse =
    inner request (sendResponse . mapResponseHeaders ((hCacheControl, "no-store") :))
