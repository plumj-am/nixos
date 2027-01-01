{
  description = "plumjam's NixOS Configuration Collection";

  outputs = inputs: import ./outputs.nix inputs;

  inputs = {
    autolith = {
      url = "github:lambda-symbolics/autolith?ref=refs/tags/v0.84.0";
      inputs.flake-parts.follows = "flake-parts";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    comfyui = {
      url = "github:utensils/comfyui-nix?ref=refs/tags/v0.50.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
    };
    disko = {
      url = "github:nix-community/disko";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    fenix = {
      url = "github:nix-community/fenix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ferron = {
      url = "github:plumj-am/ferron?ref=refs/heads/patch/plumjam-ysopoppnlqsm";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    gerrit-autosubmit = {
      url = "git+ssh://forgejo@git.plumj.am/plumjam/gerrit-autosubmit";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
      inputs.crane.follows = "omp/crane";
    };
    grove = {
      url = "git+ssh://git@github.com/grove-systems/grove";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.fenix.follows = "fenix";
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
      #
      # Waiting for: https://github.com/NousResearch/hermes-agent/pull/172514
      url = "github:plumj-am/hermes-agent?ref=refs/heads/patch/plumjam-ywvmomkvkrxl";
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
    jj-stack = {
      url = "github:bos/jj-stack?ref=refs/tags/v0.1.9";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    # Waiting for this: <https://github.com/NixOS/nixpkgs/pull/576743>
    mitos = {
      url = "github:mitos-editor/mitos?ref=refs/tags/v0.4.0";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    mix = {
      url = "github:quality-forks/mix?ref=refs/pull/14/head";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.flake-compat.follows = "";
    };
    nirinit = {
      url = "github:plumj-am/nirinit?ref=refs/heads/patch/plumjam-ppnruzqnptvx";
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
      url = "github:nix-darwin/nix-darwin?ref=refs/heads/master";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL?ref=refs/heads/main";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-compat.follows = "";
    };
    omp = {
      url = "github:can1357/oh-my-pi?ref=refs/tags/v19.9.1";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.nixpkgs-darwin-x64.follows = "nixpkgs";
      inputs.bun2nix.inputs.flake-parts.follows = "flake-parts";
      inputs.bun2nix.inputs.treefmt-nix.follows = "treefmt";
      # We never build for x86_64-darwin, so the darwin-x64 variant can reuse
      # the main bun2nix node (its `systems` input is the only difference).
      inputs.bun2nix-darwin-x64.follows = "omp/bun2nix";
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
      url = "github:rustfs/rustfs?ref=refs/tags/1.1.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "omp/rust-overlay";
    };
    rust-glancer = {
      url = "github:rust-glancer/rust-glancer?ref=refs/tags/v0.6.0";
      inputs.nixpkgs.follows = "nixpkgs";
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
    systemd-nix = {
      url = "github:lucperkins/systemd.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    tern = {
      # TODO: once flake is in a tagged release
      # url = "github:stencil-hq/tern?ref=refs/tags/v1.0.8";
      url = "github:stencil-hq/tern";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    treefmt = {
      url = "github:numtide/treefmt-nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    typed = {
      url = "github:plumj-am/typed.nix";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    ublock = {
      flake = false;
      url = "github:imputnet/uBlock";
    };
  };
}
