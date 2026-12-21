{
  description = "appvol — volume control for the audio streams of the focused window (KDE Plasma 6 on Wayland)";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      systems = [ "x86_64-linux" "aarch64-linux" ];
      forAllSystems = f: nixpkgs.lib.genAttrs systems (system: f nixpkgs.legacyPackages.${system});
    in
    {
      packages = forAllSystems (pkgs: import ./nix/packages.nix { inherit pkgs self; });

      # The module takes the flake as its first argument, so it reaches its own
      # packages without the user having to wire an overlay.
      nixosModules.appvol = import ./nix/module.nix self;
      nixosModules.default = self.nixosModules.appvol;

      # For a configuration that would rather say pkgs.appvol than reach into the
      # flake: add this to nixpkgs.overlays.
      overlays.default = final: prev: {
        appvol = self.packages.${prev.stdenv.hostPlatform.system}.appvol;
        appvol-gui = self.packages.${prev.stdenv.hostPlatform.system}.appvol-gui;
      };

      devShells = forAllSystems (pkgs: import ./nix/devshell.nix { inherit pkgs; });
    };
}
