{
  description = "Behold my flake-inator!";

  inputs = {
    # Return to nixos-unstable once it includes https://github.com/NixOS/nixpkgs/pull/605193
    nixpkgs.url = "github:pranav-sivaraman/nixpkgs/push-uumrvxlzpmqy";

    # Remove with modules/nixos/systemd.nix once nixpkgs ships systemd >= 262.3.
    systemd-entry-token-fix = {
      url = "file+https://github.com/systemd/systemd/commit/b1f7f122865387fa0e9219be4694c79c913d9592.patch";
      flake = false;
    };

    flake-parts.url = "github:hercules-ci/flake-parts";
    flake-parts.inputs.nixpkgs-lib.follows = "nixpkgs";

    # TODO: Revisit nixhelm. Here it mainly supplies chart metadata (repo URL,
    # chart name, and version), while Flux downloads the chart at runtime.
    # Updating nixhelm via flake.lock gives little visibility into whether a
    # version bump addresses a CVE or contains a breaking change. Consider
    # explicit pins with release-note links, or vendoring and publishing
    # charts through our own OCI artifact for stronger reproducibility.
    nixhelm.url = "github:nix-community/nixhelm";
    nixhelm.inputs.nixpkgs.follows = "nixpkgs";

    nixidy = {
      url = "github:arnarg/nixidy";
      inputs.nixpkgs.follows = "nixpkgs";
    };

    import-tree.url = "github:denful/import-tree";

    preservation.url = "github:nix-community/preservation";

    disko.url = "github:nix-community/disko";
    disko.inputs.nixpkgs.follows = "nixpkgs";

    treefmt-nix.url = "github:numtide/treefmt-nix";
    treefmt-nix.inputs.nixpkgs.follows = "nixpkgs";

    sops-nix.url = "github:Mic92/sops-nix";
    sops-nix.inputs.nixpkgs.follows = "nixpkgs";

    home-manager.url = "github:nix-community/home-manager";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";

    rose-pine-fish = {
      url = "github:rose-pine/fish";
      flake = false;
    };
    llm-agents.url = "github:numtide/llm-agents.nix";
    llm-agents.inputs.flake-parts.follows = "flake-parts";
    llm-agents.inputs.nixpkgs.follows = "nixpkgs";
    rose-pine-btop.url = "github:rose-pine/btop";
    rose-pine-btop.flake = false;
    rose-pine-tmtheme.url = "github:rose-pine/tm-theme";
    rose-pine-tmtheme.flake = false;
    nvf.url = "github:notashelf/nvf";
    nvf.inputs.nixpkgs.follows = "nixpkgs";
    nur.url = "github:nix-community/NUR";
    nur.inputs.flake-parts.follows = "flake-parts";
    nur.inputs.nixpkgs.follows = "nixpkgs";
    nix-darwin.url = "github:nix-darwin/nix-darwin";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs = inputs: inputs.flake-parts.lib.mkFlake { inherit inputs; } (inputs.import-tree ./modules);
}
