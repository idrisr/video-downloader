{ mkDerivation
, aeson
, base
, bytestring
, http-types
, lib
, network-uri
, process
, QuickCheck
, servant
, servant-server
, tasty
, tasty-hunit
, tasty-quickcheck
, text
, transformers
, wai
, wai-extra
, warp
, yt-dlp
}:
mkDerivation {
  pname = "urlq-server";
  version = "0.1.0.0";
  src = ./.;
  isLibrary = false;
  isExecutable = true;
  executableSystemDepends = [ yt-dlp ];
  executableHaskellDepends = [
    aeson
    base
    bytestring
    http-types
    network-uri
    process
    servant
    servant-server
    text
    transformers
    wai
    wai-extra
    warp
  ];
  testHaskellDepends = [
    aeson
    base
    bytestring
    http-types
    network-uri
    process
    QuickCheck
    servant
    servant-server
    tasty
    tasty-hunit
    tasty-quickcheck
    text
    transformers
    wai
    wai-extra
    warp
  ];
  license = lib.licenses.mit;
  mainProgram = "urlq-server";
}
