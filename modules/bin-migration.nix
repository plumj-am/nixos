{ self, ... }:
{
  flake.nixosModules.default = self.nixosModules.bin-migration;
  flake.nixosModules.bin-migration =
    {
      pkgs,
      lib,
      ...
    }:
    let
      inherit (lib.lists) singleton;
    in
    {
      # Nixpkgs turns `/bin` into a symlink to `usr/bin` and expects the old
      # directory to contain only sh. Extra entries survive the exchange in
      # `/.bin.tmp` and make rmdir fail, so the next activation cannot replace
      # `/bin`. Move reusable entries to `/usr/bin` and drop the rest first.
      system.activationScripts."bin-migration" = {
        deps = singleton "stdio";
        text = "${pkgs.writers.writeNu "bin-migration.nu" # nu
          ''
            def path-meta [path: path] {
              try { ls --long --directory --full-paths $path | first } | default null
            }

            def migrate-bin-entries [source: path, usr_bin: path, skip_bin_link: bool] {
              let entries = ls --all --long --full-paths $source

              mut dest_names = ls --all --long --full-paths $usr_bin
              | get name
              | each { $in | path basename }

              for entry in $entries {
                let name = $entry.name | path basename
                if $name in ["sh" ".sh.tmp"] { continue }

                let is_symlink = $entry.type == "symlink"
                if $skip_bin_link and $name == "bin" and $is_symlink { continue }

                if $is_symlink and (not ($entry.name | path exists)) {
                  rm --permanent --force $entry.name
                } else if $name in $dest_names {
                  rm --permanent --recursive --force $entry.name
                } else {
                  mv --force $entry.name ($usr_bin | path join $name)

                  $dest_names ++= [$name]
                }
              }
            }

            def main [--root: string = "/"] {
              let root = $root | path expand
              let usr_bin = $root | path join "usr/bin"
              let bin_dir = $root | path join "bin"
              let tmp_dir = $root | path join ".bin.tmp"
              mkdir $usr_bin

              let bin_meta = path-meta $bin_dir
              if $bin_meta != null and $bin_meta.type == "dir" {
                migrate-bin-entries $bin_dir $usr_bin false

                rm --permanent --force ($bin_dir | path join ".sh.tmp")
              }

              let tmp_meta = path-meta $tmp_dir
              if $tmp_meta != null and $tmp_meta.type == "dir" {
                migrate-bin-entries $tmp_dir $usr_bin true
              }
              if $tmp_meta != null {
                rm --permanent --recursive --force $tmp_dir
              }
            }
          ''
        }";
      };

      # The upstream binsh snippet assumes no stale `/.bin.tmp` directory.
      system.activationScripts.binsh.deps = singleton "bin-migration";
    };
}
