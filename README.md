# plumjam's Dendritic NixOS Configuration

Dendritic NixOS configurations for 8 personal machines:

| Name      | System  | Platform       | Uses                     | Active |
| --------- | ------- | -------------- | ------------------------ | :----: |
| Blackwell | Server  | x86_64-linux   | nixos-unstable-small[^1] |        |
| Date      | Laptop  | x86_64-linux   | nixos-unstable-small[^1] |   ✔    |
| Kiwi      | Server  | x86_64-linux   | nixos-unstable-small[^1] |   ✔    |
| Lime      | Macbook | aarch64-darwin | nix-darwin[^2]           |        |
| Pear      | WSL     | x86_64-linux   | nixos-wsl[^3]            |   ✔    |
| Plum      | Server  | x86_64-linux   | nixos-unstable-small[^1] |   ✔    |
| Sloe      | Server  | x86_64-linux   | nixos-unstable-small[^1] |   ✔    |
| Yuzu      | Desktop | x86_64-linux   | nixos-unstable-small[^1] |   ✔    |

[^1]: [nixos-unstable-small](https://nixos.wiki/wiki/Nix_channels#:~:text=nixos%2Dunstable%2Dsmall)

[^2]: [nix-darwin](https://github.com/nix-darwin/nix-darwin)

[^3]: [nixos-wsl](https://github.com/nix-community/NixOS-WSL)

## Features

- Multiple [hosts](./hosts)
- Determinate Nix for all systems
- Dendritic structure with [flake-parts](https://github.com/hercules-ci/flake-parts)
- [Hjem](https://github.com/feel-co/hjem) for $HOME management
- No `specialArgs` or janky passing around of configs between layers[^4]

[^4]:
    Apart from inherit `specialArgs = { inherit inputs; };` for each host. It is necessary for any
    host configuration.

## How it works

Almost everything lives under `modules/`.

Each module (for the most part) is grouped by feature as opposed to individual
applications/services. Using [flake-parts](https://github.com/hercules-ci/flake-parts), these
modules live at `flake.{common,darwin,nixos,service}Modules`.

Modules contain 1 or more of the following:

```
flake.<class>Modules.<aspect> = {}
```

For example, we can configure a shared git config for all platforms then add platform specific
configs too:

```nix
{
  flake.commonModules.git = { /* ... */ };
  # and/or
  flake.nixosModules.git = { /* ... */ };
  flake.darwinModules.git = { /* ... */ };
}
```

`hjem` modules are included within the `{common,darwin,nixos}Modules` via `hjem.extraModule` as can
be seen below. `hjemModule` is a custom option that lets me use `hjem.extraModules = []` as a
`singleton` without needing to specify it every time. See [`modules/hjem.nix`](./modules/hjem.nix)
for the implementation but, note that there is no implementation for `common` due to how the
`common` class works (by auto-merging). See the "Other comments" section below for more details.

```nix
{
  flake.commonModules.tern =
    {
      pkgs,
      config,
      lib,
      ...
    }:
    let
      inherit (lib.meta) getExe;
      inherit (config) theme;
    in
    {
      hjemModule = {
        # ... hjem specific config
      };
      # ... rest of config
    }
}
```

Systems are constructed using [`libs/systems.nix`](./libs/systems.nix) helpers in
[`hosts/`](./hosts).

## Flake outputs

There are several packages and service modules exposed in this flake which you can use.

> [!NOTE]
> `inputs.grove` is a private flake input I use for some parts of my configs. If you face any issues
> using the packages/services below, just set this to ignore it (you won't need it):
> `inputs.plumjam.inputs.grove.follows = "";`.

### Packages

There are a few programs I have packaged with Nix available in [`packages`](./packages) which you
can consume and use in your own configs:

- [`headroom`](./packages/headroom) ([source](https://github.com/headroomlabs-ai/headroom))
- [`maiao`](./packages/maiao) ([source](https://github.com/runetes/maiao))
- [`omp-plugins`](./packages/omp-plugins) ([source](https://github.com/can1357/oh-my-pi))
- [`raddebugger`](./packages/raddebugger) ([source](https://github.com/EpicGames/raddebugger))
- [`tern`](./packages/tern) (currently closed beta - bring your own source)
- [`tern-plugins`](./packages/tern-plugins)

Custom packages for my own use but also part of this flake:

- `default` ([`packages/rebuild`](./packages/rebuild), providing `rebuild` including its `theme`
  subcommand)
- `pick-wallpaper`
- `nu-helpers`

### Services

I also offer a few services packaged as NixOS modules in [`services/`](./services) which you can
consume and use in your own configs:

- [`rustic`](./services/rustic) ([source](https://github.com/rustic-rs/rustic))
- [`tarssh`](./services/tarssh) ([source](https://github.com/Freaky/tarssh))
- [`headroom`](./services/headroom) ([source](https://github.com/headroomlabs-ai/headroom))

## Other tools

### Secrets

All secrets are handled by [sops-nix](https://github.com/mic92/sops-nix).

### Imports

Imports are handled by an `importTree` function in [`outputs.nix`](./outputs.nix). It automatically
imports all nix files in the specified directories ([`hosts/`](./hosts), [`options/`](./options),
[`modules/`](./modules), [`packages/`](./packages), and [`services/`](./services) in my case;
[`libs/`](./libs) is loaded directly into `nixpkgs.lib.extend`). Directories and files prefixed with
`_` are excluded e.g. `_scripts/` or `_private.nix` would be excluded.

### Library

There may be unfamiliar functions/helpers in some files - these come from [`libs/`](./libs) via
nixpkgs' `lib.extend`.

### Theming

I have a custom theming setup which can be seen in [`modules/theme.nix`](./modules/theme.nix). It's
a relatively simple toggle between light and dark changed by running the default package:
`nix run -- theme <light|dark>` or via the installed package: `rebuild theme <light|dark>`. It
automatically updates colour schemes and refreshes necessary applications to apply changes.

Both variants are built as specialisations. The themes use the gruvbox palettes defined in
[`modules/theme.nix`](./modules/theme.nix) and some base16 colours for applications that can make
use of them.

### Deploying

[`packages/rebuild`](./packages/rebuild) is where rebuilds, rollbacks, and theme switches take
place.

`rebuild` always builds on the current machine. `rebuild deploy <host>` copies the built closure to
the target and activates it; `rebuild rollback <host>` lists the target's system generations and
activates the one you pick.

The active theme specialisation survives rebuilds: [`rebuild`](./packages/rebuild) reads the running
theme from `/etc/theme.json` and re-applies the matching specialisation.

## Other comments

The previous version of my configurations can be seen on the
[pre-dendritic](https://git.plumj.am/plumjam/nixos/src/branch/pre-dendritic) branch if you are
interested. The dendritic version was merged from pull request
[#1](https://git.plumj.am/plumjam/nixos/pulls/1) in commit
[#750cdc5fba](https://git.plumj.am/plumjam/nixos/commit/750cdc5fba89d8d29961cf9255bf6029d0bb8465) on
2026-01-29.

A version using [Hjem Rum](https://github.com/snugnug/hjem-rum) can be seen on the
[hjem-rum](https://git.plumj.am/plumjam/nixos/src/branch/hjem-rum) branch. Hjem Rum was removed in
pull request [#2](https://git.plumj.am/plumjam/nixos/pulls/2) in commit
[962048fa7a](https://git.plumj.am/plumjam/nixos/commit/962048fa7a385d7663ee7a007d23e857586e1136) on
2026-02-01. I'd like to mention that it is an excellent tool! I just didn't really need it and I
already use generators or write config files directly for the most part anyway.

`osConfig` comes from Hjem and can be used to access the system-level `config` alongside the hjem
level `config`.

`flake.commonModules` works by merging automatically with `flake.{darwin,nixos}Modules`. Basically,
all the `commonModules` aspects can be accessed from either `commonModules`, `nixosModules`, or
`darwinModules`.

If you're interested in learning more about dendritic Nix, feel free to learn from my config and
consider checking the following links:

- <https://dendrix.oeiuwq.com/Dendritic.html>
- <https://github.com/Doc-Steve/dendritic-design-with-flake-parts>

Sites I found helpful for Nix settings/options/lib:

- <https://mynixos.com>
- <https://nix-darwin.github.io/nix-darwin/manual>
- <https://teu5us.github.io/nix-lib.html>

Documentation for flake-parts:

- <https://flake.parts>

## Contributing

If you're more experienced with this style of configuration, I'm happy to accept criticism or
suggestions for improvements via an issue or pull request.

## Map

The structure of the repository and a few key files are highlighted below:

```sh
.
├── hosts/             # Host outputs
│   └── facter/        # Facter system reports
├── libs/              # nixpkgs library extensions
├── packages/          # Package outputs
├── services/          # Service module outputs
├── modules/           # Module outputs
│   ├── theme.nix      # System-wide theming
│   ├── ...
│   ├── ai/            # AI tools
├── secrets/           # Secrets managed by sops
│   └── ...
├── outputs.nix        # Flake outputs
├── flake.lock
├── flake.nix
└── ...
```

## License

```
The MIT License (MIT)

Copyright (c) 2025-present plumjam <git@plumj.am>

Permission is hereby granted, free of charge, to any person obtaining a copy of
this software and associated documentation files (the "Software"), to deal in
the Software without restriction, including without limitation the rights to
use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of
the Software, and to permit persons to whom the Software is furnished to do so,
subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS
FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR
COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER
IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN
CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
```
