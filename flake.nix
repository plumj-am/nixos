{
  description = "plumjam's NixOS Configuration Collection";

  outputs = inputs: import ./outputs.nix inputs;

  inputs = {
    autolith = {
      url = "github:lambda-symbolics/autolith?ref=refs/tags/v0.72.2";
      # Not following our nixpkgs: our `cargo-setup-hook` exports
      # LIBGIT2_NO_VENDOR=1, but autolith's `fff-c` builds vendored git2 and
      # lists no libgit2 input, so the build aborts.
      inputs.flake-parts.follows = "flake-parts";
    };
    comfyui = {
      url = "github:utensils/comfyui-nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    evix = {
      # evix links `nixVersions.nix_2_35`; the pinned unstable-small carries it.
      url = "github:manic-systems/evix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    fast-nix-gc = {
      url = "github:Mic92/fast-nix-gc";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nix-darwin.follows = "nix-darwin";
    };
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ferron = {
      url = "github:plumj-am/ferron/patch/PlumJam-lulvvzznxuyo";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    gerrit-autosubmit = {
      url = "git+ssh://forgejo@git.plumj.am/plumjam/gerrit-autosubmit";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
      inputs.crane.follows = "autolith/crane";
    };
    grove = {
      url = "git+ssh://git@github.com/grove-systems/grove";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
      inputs.kache.follows = "kache";
      inputs.flake-parts.follows = "flake-parts";
    };
    helium = {
      url = "github:amaanq/helium-flake";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hermes-agent = {
      # Not following our nixpkgs: its `pm-packages.nix` patches patchelf for
      # the 0.19.2 header-overlap bug, and the patch cannot apply to the older
      # patchelf our channel pins.
      url = "github:NousResearch/hermes-agent";
      inputs.flake-parts.follows = "flake-parts";
      inputs.home-manager.follows = "";
    };
    hjem = {
      url = "github:feel-co/hjem";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    hokum = {
      url = "github:anomalyco/hokum";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    homebrew = {
      url = "github:zhaofengli/nix-homebrew";
    };
    homebrew-cask = {
      url = "github:homebrew/homebrew-cask";
      flake = false;
    };
    homebrew-core = {
      url = "github:homebrew/homebrew-core";
      flake = false;
    };
    jujutsu = {
      url = "github:jj-vcs/jj?ref=refs/tags/v0.46.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "kache/rust-overlay";
    };
    jj-stack = {
      url = "github:bos/jj-stack?rev=5e7ac3bf753bafeea44d7a91b8fdfffa84e6db6c"; # Track the next release once out (>0.1.8).
      inputs.nixpkgs.follows = "nixpkgs";
    };
    kache = {
      url = "github:kunobi-ninja/kache";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.treefmt-nix.follows = "treefmt";
    };
    # Waiting for this: <https://github.com/NixOS/nixpkgs/pull/576743>
    mitos = {
      url = "github:mitos-editor/mitos?ref=refs/tags/v0.2.1";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nirinit = {
      url = "github:amaanq/nirinit";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
    };
    nixos-core = {
      url = "github:manic-systems/nixos-core";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixpkgs = {
      url = "https://channels.nixos.org/nixos-unstable-small/nixexprs.tar.zst";
    };
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL/main";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-compat.follows = "";
    };
    omp = {
      url = "github:can1357/oh-my-pi";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-darwin-x64.follows = "nixpkgs";
      inputs.crane.follows = "autolith/crane";
      inputs.rust-overlay.follows = "kache/rust-overlay";
      inputs.bun2nix.inputs.flake-parts.follows = "flake-parts";
      inputs.bun2nix.inputs.treefmt-nix.follows = "treefmt";
      inputs.bun2nix-darwin-x64.inputs.flake-parts.follows = "flake-parts";
      inputs.bun2nix-darwin-x64.inputs.treefmt-nix.follows = "treefmt";
    };
    opencode = {
      url = "github:anomalyco/opencode";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    plumj-am = {
      url = "github:plumj-am/plumj.am";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
    };
    flake-parts = {
      url = "github:hercules-ci/flake-parts";
      inputs.nixpkgs-lib.follows = "nixpkgs";
    };
    rex = {
      url = "https://pkgs.superlogical.com/rex/nix/snapshot.tar.gz";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    rustfs = {
      url = "github:rustfs/rustfs/1.0.5";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "kache/rust-overlay";
    };
    sops = {
      url = "github:Mic92/sops-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    steam-config = {
      url = "github:different-name/steam-config-nix";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    tarmac = {
      url = "github:Mic92/nix-tarmac";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ublock = {
      flake = false;
      url = "github:imputnet/uBlock";
    };
  };
}
