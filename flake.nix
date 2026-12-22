{
  description = "Tiny NixOS server image";

  inputs.nixpkgs.url = "path:/nix/store/vgmdc5mrvn9byp027m0pyj4rixgciw5r-source";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      lib = nixpkgs.lib;
      pkgs = import nixpkgs { inherit system; };

      # Config including the raw-efi disk-image variant modules.
      imageConfig =
        self.nixosConfigurations.smol.config.system.build.images.raw-efi.passthru.config;

      rawImage = import "${nixpkgs}/nixos/lib/make-disk-image.nix" {
        config = imageConfig;
        inherit lib pkgs;
        format = "raw";
        partitionTableType = "efi";
        baseName = "smol";
        # Don't copy the whole nixpkgs channel (~209 MiB) into the image.
        copyChannel = false;
        bootSize = "64M";
        additionalSpace = "32M";
      };

      compressed = pkgs.runCommand "smol.img.zst" { nativeBuildInputs = [ pkgs.zstd ]; } ''
        mkdir -p $out
        zstd -19 -T0 ${rawImage}/smol.img -o $out/smol.img.zst
      '';
    in
    {
      nixosConfigurations.smol = lib.nixosSystem {
        inherit system;
        modules = [ ./configuration.nix ];
      };

      packages.${system} = {
        default = rawImage;
        raw-efi = rawImage;
        compressed = compressed;
        # Stock variant, handy for comparison
        raw-efi-stock =
          self.nixosConfigurations.smol.config.system.build.images.raw-efi;
      };
    };
}
