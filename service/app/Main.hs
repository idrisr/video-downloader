{-# LANGUAGE DataKinds #-}
{-# LANGUAGE DeriveGeneric #-}
{-# LANGUAGE OverloadedStrings #-}
{-# LANGUAGE TypeOperators #-}

module Main (main) where

import Control.Exception (IOException, try)
import Control.Monad.IO.Class (liftIO)
import Data.Aeson (FromJSON (..), ToJSON, encode, object, (.:), (.:?), (.=), withObject)
import qualified Data.Text as Text
import GHC.Generics (Generic)
import Network.HTTP.Types (hCacheControl)
import Network.URI (URI (..), URIAuth (..), parseURI)
import Network.Wai (Middleware, mapResponseHeaders)
import Network.Wai.Handler.Warp (HostPreference, defaultSettings, runSettings, setHost, setPort)
import Network.Wai.Middleware.RequestLogger (logStdout)
import Servant
import System.IO (Handle)
import System.Process (ProcessHandle, createProcess, getPid, proc)


data IngestPayload = IngestPayload
  { url :: Text.Text
  , title :: Maybe Text.Text
  , source :: Maybe Text.Text
  , capturedAt :: Maybe Text.Text
  }
  deriving (Generic, Show)

instance FromJSON IngestPayload where
  parseJSON = withObject "IngestPayload" $ \obj ->
    IngestPayload
      <$> obj .: "url"
      <*> obj .:? "title"
      <*> obj .:? "source"
      <*> obj .:? "captured_at"

newtype StatusResponse = StatusResponse
  { status :: Text.Text
  }
  deriving (Generic)

instance ToJSON StatusResponse

api :: Proxy API
api = Proxy

type API =
  "ingest" :> ReqBody '[JSON] IngestPayload :> Post '[JSON] StatusResponse
    :<|> "ingest" :> Verb 'OPTIONS 204 '[JSON] NoContent


defaultHost :: HostPreference
defaultHost = "127.0.0.1"

defaultPort :: Int
defaultPort = 17845

ytdlpCommand :: [String]
ytdlpCommand = ["yt-dlp", "--cookies-from-browser", "firefox"]

main :: IO ()
main = do
  let settings = setHost defaultHost $ setPort defaultPort defaultSettings
  putStrLn "listening on http://127.0.0.1:17845/ingest"
  runSettings settings (logStdout (noStore (serve api server)))

server :: Server API
server = ingestHandler :<|> optionsHandler

optionsHandler :: Handler NoContent
optionsHandler = do
  liftIO $ putStrLn "OPTIONS /ingest 204"
  pure NoContent

ingestHandler :: IngestPayload -> Handler StatusResponse
ingestHandler payload = do
  let rawUrl = Text.strip (url payload)
  if Text.null rawUrl
    then do
      liftIO $ putStrLn "POST /ingest 400 missing_url"
      throwJson err400 "missing_url"
    else
      if not (validUrl rawUrl)
        then do
          liftIO $ putStrLn ("POST /ingest 400 invalid_url url=" <> Text.unpack rawUrl)
          throwJson err400 "invalid_url"
        else do
          ok <- liftIO (spawnYtdlp rawUrl)
          if ok
            then do
              liftIO $ putStrLn ("POST /ingest 200 url=" <> Text.unpack rawUrl)
              pure (StatusResponse "ok")
            else do
              liftIO $ putStrLn ("POST /ingest 500 url=" <> Text.unpack rawUrl)
              throwJson err500 "yt_dlp_failed"

spawnYtdlp :: Text.Text -> IO Bool
spawnYtdlp rawUrl = do
  let args = ytdlpCommand <> [Text.unpack rawUrl]
  case args of
    [] -> do
      putStrLn ("yt-dlp failed (missing command) url=" <> Text.unpack rawUrl)
      pure False
    (cmd : rest) -> do
      result <-
        try (createProcess (proc cmd rest)) ::
          IO
            (Either IOException (Maybe Handle, Maybe Handle, Maybe Handle, ProcessHandle))
      case result of
        Left err -> do
          putStrLn ("yt-dlp failed (" <> show err <> ") url=" <> Text.unpack rawUrl)
          pure False
        Right (_, _, _, processHandle) -> do
          mpid <- getPid processHandle
          case mpid of
            Nothing -> putStrLn ("yt-dlp started url=" <> Text.unpack rawUrl)
            Just pid ->
              putStrLn ("yt-dlp started pid=" <> show pid <> " url=" <> Text.unpack rawUrl)
          pure True

validUrl :: Text.Text -> Bool
validUrl rawUrl =
  case parseURI (Text.unpack rawUrl) of
    Nothing -> False
    Just uri ->
      let scheme = uriScheme uri
          host = Text.toLower . Text.pack $ uriRegNameFrom uri
       in (scheme == "http:" || scheme == "https:") && isAllowedHost host

uriRegNameFrom :: URI -> String
uriRegNameFrom uri =
  case uriAuthority uri of
    Nothing -> ""
    Just auth -> uriRegName auth

isAllowedHost :: Text.Text -> Bool
isAllowedHost host =
  host == "youtube.com"
    || Text.isSuffixOf ".youtube.com" host
    || host == "youtu.be"

throwJson :: ServerError -> Text.Text -> Handler a
throwJson base msg =
  throwError
    base
      { errBody = encode (object ["error" .= msg])
      , errHeaders = [("Content-Type", "application/json")]
      }

noStore :: Middleware
noStore app request respond =
  app request (respond . mapResponseHeaders ((hCacheControl, "no-store") :))
