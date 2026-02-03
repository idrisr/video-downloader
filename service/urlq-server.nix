{ writeShellApplication, yt-dlp, urlqServerHs }:
writeShellApplication {
  name = "urlq-server";
  runtimeInputs = [ yt-dlp ];
  text = ''
    exec ${urlqServerHs}/bin/urlq-server "$@"
  '';
}
