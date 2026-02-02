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
        , testProperty "rejects invalid host in batch" $
            forAll (urlBatchWithInvalidGen invalidHostUrlGen) $ \urlValues ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBodyBatch urlValues)
                    pure (status == status400)
        , testProperty "rejects invalid scheme" $
            forAll invalidSchemeUrlGen $ \urlValue ->
                ioProperty $ do
                    status <- postStatus (app (const (pure True))) (mkBody urlValue)
                    pure (status == status400)
        , testProperty "rejects invalid scheme in batch" $
            forAll (urlBatchWithInvalidGen invalidSchemeUrlGen) $ \urlValues ->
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
validUrlGen = do
    scheme <- elements ["http", "https"]
    host <- allowedHostGen
    path <- optionalPathGen
    pure (scheme <> "://" <> host <> path)

invalidHostUrlGen :: Gen String
invalidHostUrlGen = do
    scheme <- elements ["http", "https"]
    host <- invalidHostGen
    path <- optionalPathGen
    pure (scheme <> "://" <> host <> path)

invalidSchemeUrlGen :: Gen String
invalidSchemeUrlGen = do
    scheme <- elements ["ftp", "file", "gopher", "ws", "wss"]
    host <- allowedHostGen
    path <- optionalPathGen
    pure (scheme <> "://" <> host <> path)

allowedHostGen :: Gen String
allowedHostGen =
    elements
        [ "youtube.com"
        , "youtu.be"
        ]
        >>= \host ->
            case host of
                "youtube.com" -> do
                    useSubdomain <- elements [True, False]
                    if useSubdomain
                        then do
                            label <- hostLabelGen
                            pure (label <> ".youtube.com")
                        else pure "youtube.com"
                _ -> pure host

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

optionalPathGen :: Gen String
optionalPathGen = do
    usePath <- elements [True, False]
    if usePath
        then do
            segs <- chooseInt (1, 3)
            parts <- mapM (const pathSegmentGen) [1 .. segs]
            pure ("/" <> concatMap (<> "/") parts)
        else pure ""

pathSegmentGen :: Gen String
pathSegmentGen = do
    len <- chooseInt (1, 10)
    chars <- listOf1 (elements (['a' .. 'z'] ++ ['0' .. '9'] ++ ['-'] ++ ['_']))
    pure (take len chars)

endsWith :: String -> String -> Bool
endsWith suffix value = reverse suffix `prefixOf` reverse value

prefixOf :: String -> String -> Bool
prefixOf [] _ = True
prefixOf _ [] = False
prefixOf (x : xs) (y : ys) = x == y && prefixOf xs ys
