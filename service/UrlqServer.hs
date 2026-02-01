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
import Control.Monad (guard)
import Control.Monad.IO.Class (liftIO)
import Control.Monad.Trans.Maybe (MaybeT (..), runMaybeT)
import Data.Aeson (FromJSON, ToJSON, encode, object, (.=))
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

data IngestPayload = IngestPayload {url :: T.Text}
    deriving (Generic, Show, FromJSON)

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

app :: (T.Text -> IO Bool) -> Application
app spawn = noStore (serve api (server spawn))

server :: (T.Text -> IO Bool) -> Server API
server spawn = ingestHandler spawn :<|> optionsHandler

optionsHandler :: Handler NoContent
optionsHandler = liftIO (putStrLn "OPTIONS /ingest 204") >> pure NoContent

ingestHandler :: (T.Text -> IO Bool) -> IngestPayload -> Handler StatusResponse
ingestHandler spawn payload = do
    let rawUrl = T.strip (url payload)
    validated <- runMaybeT $ do
        nonEmpty <- MaybeT (pure (nonEmptyText rawUrl))
        guard (validUrl nonEmpty)
        pure nonEmpty
    case validated of
        Nothing ->
            if T.null rawUrl
                then do
                    liftIO $ putStrLn "POST /ingest 400 missing_url"
                    throwJson err400 "missing_url"
                else do
                    liftIO $ putStrLn ("POST /ingest 400 invalid_url url=" <> T.unpack rawUrl)
                    throwJson err400 "invalid_url"
        Just okUrl -> do
            ok <- liftIO (spawn okUrl)
            if ok
                then do
                    liftIO $ putStrLn ("POST /ingest 200 url=" <> T.unpack okUrl)
                    pure (StatusResponse "ok")
                else do
                    liftIO $ putStrLn ("POST /ingest 500 url=" <> T.unpack okUrl)
                    throwJson err500 "yt_dlp_failed"

spawnYtdlp :: T.Text -> IO Bool
spawnYtdlp rawUrl = do
    let args = ytdlpCommand <> [T.unpack rawUrl]
    case args of
        [] -> do
            putStrLn ("yt-dlp failed (missing command) url=" <> T.unpack rawUrl)
            pure False
        (cmd : rest) -> do
            result <-
                try (createProcess (proc cmd rest)) ::
                    IO
                        (Either IOException (Maybe Handle, Maybe Handle, Maybe Handle, ProcessHandle))
            case result of
                Left err -> do
                    putStrLn ("yt-dlp failed (" <> show err <> ") url=" <> T.unpack rawUrl)
                    pure False
                Right (_, _, _, processHandle) -> do
                    mpid <- getPid processHandle
                    case mpid of
                        Nothing -> putStrLn ("yt-dlp started url=" <> T.unpack rawUrl)
                        Just pid ->
                            putStrLn ("yt-dlp started pid=" <> show pid <> " url=" <> T.unpack rawUrl)
                    pure True

validUrl :: T.Text -> Bool
validUrl rawUrl =
    case parseURI (T.unpack rawUrl) of
        Nothing -> False
        Just uri ->
            let scheme = uriScheme uri
                host = T.toLower . T.pack $ uriRegNameFrom uri
             in (scheme == "http:" || scheme == "https:") && isAllowedHost host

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

nonEmptyText :: T.Text -> Maybe T.Text
nonEmptyText value = if T.null value then Nothing else Just value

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
