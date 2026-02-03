{
  description = "URL Queue Capture browser extension";

  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/25.11";
    home-manager = {
      url = "github:nix-community/home-manager/release-25.11";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { self, nixpkgs, home-manager }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs {
        inherit system;
        overlays = [ self.overlays.default ];
      };
      urlqTest = import ./tests/urlq.nix { inherit pkgs self home-manager; };
      urlqTestDriver = urlqTest.driver or urlqTest;
      urlqTestApp = pkgs.writeShellApplication {
        name = "urlq-test";
        text = ''
          exec ${urlqTestDriver}/bin/nixos-test-driver --interactive
        '';
      };
    in
    {
      overlays.default = final: prev: {
        urlq-server = prev.haskellPackages.callPackage ./service/default.nix { };
        transcribe-parallel = prev.callPackage ./scripts/transcribe-parallel.nix { };
        browser-extension = prev.callPackage ./browser-extension/package.nix { };
      };

      lib.urlq = {
        homeManagerModule = import ./modules/home-manager.nix;
      };

      packages.${system} =
        rec {
          inherit (pkgs) urlq-server transcribe-parallel browser-extension;
          default = browser-extension;
        };

      apps.${system} = rec {
        default = urlq-server;

        urlq-server = {
          type = "app";
          program = "${pkgs.lib.getExe self.packages.${system}.urlq-server}";
          meta = { description = "Run the URL queue ingest server."; };
        };

        urlq-test = {
          type = "app";
          program = "${pkgs.lib.getExe urlqTestApp}";
          meta = { description = "Run the URLQ NixOS integration test driver."; };
        };
      };

      checks.${system} = {
        urlq = urlqTest;
        inherit (self.packages.${system}) browser-extension urlq-server
          transcribe-parallel;
      };
    };
}
