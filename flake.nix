{
  description = "plumjam's NixOS Configuration Collection";

  outputs = inputs: import ./outputs.nix inputs;

  inputs = {
    autolith = {
      # Not following our nixpkgs: our `cargo-setup-hook` exports
      # LIBGIT2_NO_VENDOR=1, but autolith's `fff-c` builds vendored git2 and
      # lists no libgit2 input, so the build aborts.
      url = "github:lambda-symbolics/autolith?ref=refs/tags/v0.81.3";
      inputs.flake-parts.follows = "flake-parts";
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
      url = "github:plumj-am/ferron/patch/PlumJam-lulvvzznxuyo";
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
      url = "github:plumj-am/hermes-agent/patch/plumjam-ywvmomkvkrxl";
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
      inputs.rust-overlay.follows = "omp/rust-overlay";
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
      url = "github:quality-forks/mix/pull/14/head";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.flake-parts.follows = "flake-parts";
      inputs.flake-compat.follows = "";
    };
    nirinit = {
      url = "github:plumj-am/nirinit/patch/plumjam-ppnruzqnptvx";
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
      url = "github:can1357/oh-my-pi?ref=refs/tags/v19.8.15";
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
      url = "github:rustfs/rustfs/1.1.0";
      inputs.nixpkgs.follows = "nixpkgs";
      inputs.rust-overlay.follows = "omp/rust-overlay";
    };
    rust-glancer = {
      url = "github:rust-glancer/rust-glancer";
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
    # Waiting for this: https://github.com/stencil-hq/tern/pull/74
    tern = {
      url = "github:plumj-am/tern/patch/plumjam-qsynlpqkkqrp";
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
