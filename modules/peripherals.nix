{ self, ... }:
let
  corne = {
    vendorId = "4653";
    productId = "0004";
  };

  corneVendorId = (builtins.fromTOML "v = 0x${corne.vendorId}").v;
  corneProductId = (builtins.fromTOML "v = 0x${corne.productId}").v;
in
{
  flake.nixosModules.desktop = self.nixosModules.peripherals;
  flake.nixosModules.peripherals =
    { pkgs, lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      environment.systemPackages = singleton pkgs.vial;

      # `security.lockKernelModules` blocks module loading after boot, so load
      # the USB HID stack up front and keep keyboard hotplug working.
      boot.kernelModules = [
        "usbhid"
        "hid_generic"
      ];

      services.libinput = {
        enable = true;
        mouse.leftHanded = true;
        touchpad.leftHanded = true;
      };

      # Udev rules for Vial keyboard access
      typed.udev.rules = [
        {
          comment = "Universal Vial rule.";
          match = {
            KERNEL = "hidraw*";
            SUBSYSTEM = "hidraw";
            ATTRS.serial = "*vial:f64c2b3c*";
          };
          set = {
            MODE = "0660";
            GROUP = "users";
          };
          add.TAG = [ "uaccess" ];
        }
        {
          comment = "Specific rule for Corne v4.";
          match = {
            KERNEL = "hidraw*";
            SUBSYSTEM = "hidraw";
            ATTRS = {
              idVendor = corne.vendorId;
              idProduct = corne.productId;
            };
          };
          set = {
            MODE = "0660";
            GROUP = "users";
          };
          add.TAG = [ "uaccess" ];
        }
      ];
    };

  flake.darwinModules.desktop = self.darwinModules.peripherals;
  flake.darwinModules.peripherals =
    { pkgs, lib, ... }:
    let
      inherit (lib.lists) singleton;
    in
    {
      environment.systemPackages = singleton pkgs.karabiner-elements;

      hjemModule = {
        xdg.config.files."karabiner/karabiner.json" = {
          generator = pkgs.writers.writeJSON "karabiner-karabiner.json";
          value = {
            profiles = singleton {
              # Disable built-in keyboard when Corne v4 connected.
              devices = singleton {
                disable_built_in_keyboard_if_exists = true;
                identifiers = {
                  is_keyboard = true;
                  product_id = corneProductId;
                  vendor_id = corneVendorId;
                };
              };
              name = "Default profile";
              selected = true;
              virtual_hid_keyboard.keyboard_type_v2 = "ansi";
            };
          };
        };
      };
    };
}
