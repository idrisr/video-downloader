{
  inputs = {
    nixpkgs.url = "github:nixos/nixpkgs/nixos-25.05";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { nixpkgs, flake-utils, ... }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = nixpkgs.legacyPackages.${system};
        compiler = "ghc984";
      in
      {
        devShells.default = pkgs.mkShell {
          buildInputs =
            with pkgs.haskell.packages."${compiler}"; [
              fourmolu
              cabal-fmt
              implicit-hie
              ghcid
              cabal2nix
              ghc
              pkgs.ghciwatch
              cabal-install
              haskell-language-server
              pkgs.zlib
            ];
        };
      }
    );
}
