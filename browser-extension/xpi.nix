{ stdenvNoCC, zip, browser-extension }:

let
  version = "0.1.0";
in
stdenvNoCC.mkDerivation {
  pname = "url-queue-capture-extension-xpi";
  inherit version;

  src = browser-extension;
  nativeBuildInputs = [ zip ];
  dontUnpack = true;

  installPhase = ''
    runHook preInstall
    mkdir --parents "$out"
    cd "${browser-extension}"
    zip --recurse-paths "$out/url-queue-capture-extension-${version}.xpi" .
    runHook postInstall
  '';
}
