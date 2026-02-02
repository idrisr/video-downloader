{-# LANGUAGE OverloadedStrings #-}

module Main (main) where

import Network.HTTP.Types (Status, status200, status400, status500)
import Network.Wai (Application, defaultRequest, pathInfo, rawPathInfo, rawQueryString, requestHeaders, requestMethod)
import Network.Wai.Test (SRequest (..), runSession, simpleStatus, srequest)
import qualified Data.ByteString.Lazy as LBS
import qualified Data.ByteString.Lazy.Char8 as LBS8
import Data.List (intercalate)
import Test.QuickCheck (Gen, elements, forAll, ioProperty, listOf, listOf1, chooseInt)
import Test.Tasty (TestTree, defaultMain, testGroup)
import Test.Tasty.HUnit (assertEqual, testCase)
import Test.Tasty.QuickCheck (testProperty)
import UrlqServer (app)

main :: IO ()
main = defaultMain tests

tests :: TestTree
tests =
    testGroup
        "urlq-server"
        [ testCase "rejects non-youtube" $ do
            status <- postStatus (app (const (pure True))) "{\"urls\":[\"https://example.com/\"]}"
            assertEqual "status" status400 status
        , testCase "accepts youtube" $ do
            status <- postStatus (app (const (pure True))) "{\"urls\":[\"https://www.youtube.com/watch?v=test\"]}"
            assertEqual "status" status200 status
        , testCase "accepts legacy url" $ do
            status <- postStatus (app (const (pure True))) "{\"url\":\"https://www.youtube.com/watch?v=test\"}"
            assertEqual "status" status200 status
        , testCase "returns 500 when yt-dlp fails" $ do
            status <- postStatus (app (const (pure False))) "{\"urls\":[\"https://www.youtube.com/watch?v=test\"]}"
            assertEqual "status" status500 status
        , testCase "rejects empty url" $ do
            status <- postStatus (app (const (pure True))) "{\"urls\":[\"\"]}"
            assertEqual "status" status400 status
        , testProperty "accepts valid urls" $
            forAll validUrlGen $ \urlValue ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBody urlValue)
                    pure (status == status200)
        , testProperty "accepts valid url batches" $
            forAll (urlBatchGen validUrlGen) $ \urlValues ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBodyBatch urlValues)
                    pure (status == status200)
        , testProperty "rejects invalid host" $
            forAll invalidHostUrlGen $ \urlValue ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBody urlValue)
                    pure (status == status400)
        , testProperty "accepts mixed host batch" $
            forAll (urlBatchWithInvalidGen invalidHostUrlGen) $ \urlValues ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBodyBatch urlValues)
                    pure (status == status200)
        , testProperty "rejects invalid scheme" $
            forAll invalidSchemeUrlGen $ \urlValue ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBody urlValue)
                    pure (status == status400)
        , testProperty "accepts mixed scheme batch" $
            forAll (urlBatchWithInvalidGen invalidSchemeUrlGen) $ \urlValues ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBodyBatch urlValues)
                    pure (status == status200)
        , testProperty "rejects invalid youtube paths" $
            forAll invalidPathUrlGen $ \urlValue ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBody urlValue)
                    pure (status == status400)
        , testProperty "rejects invalid host batch" $
            forAll (listOf1 invalidHostUrlGen) $ \urlValues ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBodyBatch urlValues)
                    pure (status == status400)
        , testProperty "rejects invalid scheme batch" $
            forAll (listOf1 invalidSchemeUrlGen) $ \urlValues ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBodyBatch urlValues)
                    pure (status == status400)
        ]

postStatus :: Application -> LBS.ByteString -> IO Status
postStatus app' body = do
    response <- runSession (srequest (postRequest body)) app'
    pure (simpleStatus response)

postRequest :: LBS.ByteString -> SRequest
postRequest body =
    let req =
            defaultRequest
                { requestMethod = "POST"
                , rawPathInfo = "/ingest"
                , rawQueryString = ""
                , pathInfo = ["ingest"]
                , requestHeaders = [("Content-Type", "application/json")]
                }
     in SRequest req body

mkBody :: String -> LBS.ByteString
mkBody urlValue = LBS8.pack ("{\"urls\":[\"" <> urlValue <> "\"]}")

mkBodyBatch :: [String] -> LBS.ByteString
mkBodyBatch urlValues =
    LBS8.pack ("{\"urls\":[" <> intercalate "," (map quoteValue urlValues) <> "]}")

quoteValue :: String -> String
quoteValue value = "\"" <> value <> "\""

urlBatchGen :: Gen String -> Gen [String]
urlBatchGen gen =
    listOf1 gen

urlBatchWithInvalidGen :: Gen String -> Gen [String]
urlBatchWithInvalidGen invalidGen = do
    valid <- listOf1 validUrlGen
    invalid <- invalidGen
    pure (invalid : valid)

validUrlGen :: Gen String
validUrlGen =
    elements [0, 1, 2 :: Int] >>= \choice ->
        case choice of
            0 -> youtubeWatchUrlGen
            1 -> youtuShortUrlGen
            _ -> youtubeShortsUrlGen

invalidHostUrlGen :: Gen String
invalidHostUrlGen = do
    scheme <- elements ["http", "https"]
    host <- invalidHostGen
    videoId <- videoIdGen
    pure (scheme <> "://" <> host <> "/watch?v=" <> videoId)

invalidSchemeUrlGen :: Gen String
invalidSchemeUrlGen = do
    scheme <- elements ["ftp", "file", "gopher", "ws", "wss"]
    host <- youtubeHostGen
    videoId <- videoIdGen
    pure (scheme <> "://" <> host <> "/watch?v=" <> videoId)

invalidPathUrlGen :: Gen String
invalidPathUrlGen =
    elements [True, False] >>= \useYoutube ->
        if useYoutube
            then do
                scheme <- elements ["http", "https"]
                host <- youtubeHostGen
                path <- elements ["/feed/subscriptions", "/results", "/watch", "/shorts/"]
                let query =
                        case path of
                            "/watch" -> elements ["", "?v=", "?list=PL123"] >>= pure
                            _ -> pure ""
                q <- query
                pure (scheme <> "://" <> host <> path <> q)
            else do
                scheme <- elements ["http", "https"]
                pure (scheme <> "://youtu.be/")

youtubeHostGen :: Gen String
youtubeHostGen = do
    useSubdomain <- elements [True, False]
    if useSubdomain
        then do
            label <- hostLabelGen
            pure (label <> ".youtube.com")
        else pure "youtube.com"

youtubeWatchUrlGen :: Gen String
youtubeWatchUrlGen = do
    scheme <- elements ["http", "https"]
    host <- youtubeHostGen
    videoId <- videoIdGen
    extra <- elements ["", "&t=30", "&list=PL123"]
    pure (scheme <> "://" <> host <> "/watch?v=" <> videoId <> extra)

youtubeShortsUrlGen :: Gen String
youtubeShortsUrlGen = do
    scheme <- elements ["http", "https"]
    host <- youtubeHostGen
    videoId <- videoIdGen
    extra <- elements ["", "?feature=share"]
    pure (scheme <> "://" <> host <> "/shorts/" <> videoId <> extra)

youtuShortUrlGen :: Gen String
youtuShortUrlGen = do
    scheme <- elements ["http", "https"]
    videoId <- videoIdGen
    extra <- elements ["", "?t=30"]
    pure (scheme <> "://youtu.be/" <> videoId <> extra)

invalidHostGen :: Gen String
invalidHostGen = do
    label <- hostLabelGen
    tld <- elements ["com", "net", "org", "io", "dev"]
    let host = label <> "." <> tld
    if host == "youtube.com" || host == "youtu.be" || endsWith ".youtube.com" host
        then invalidHostGen
        else pure host

hostLabelGen :: Gen String
hostLabelGen = do
    first <- elements ['a' .. 'z']
    restLen <- chooseInt (0, 10)
    rest <- listOf (elements (['a' .. 'z'] ++ ['0' .. '9'] ++ ['-']))
    pure (first : take restLen rest)

videoIdGen :: Gen String
videoIdGen = do
    len <- chooseInt (6, 12)
    chars <- listOf1 (elements (['a' .. 'z'] ++ ['A' .. 'Z'] ++ ['0' .. '9'] ++ ['-'] ++ ['_']))
    pure (take len chars)

endsWith :: String -> String -> Bool
endsWith suffix value = reverse suffix `prefixOf` reverse value

prefixOf :: String -> String -> Bool
prefixOf [] _ = True
prefixOf _ [] = False
prefixOf (x : xs) (y : ys) = x == y && prefixOf xs ys
