# Pure host metadata. Nothing here may read a host's evaluated configuration:
# every consumer that used to inspect `self.nixosConfigurations` should read
# these values instead, so evaluating one host never forces another.
_: {
  hosts = {
    blackwell = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 4;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIGSi4SKhqze7ZzhJFcUF9KW/4nXX1MfvZjUqrYWNDi9c root@blackwell";
      radicleKey = "";
      storePublicKey = "blackwell-store.plumj.am:YmTvW2JngBUxfgWoKHJzxKu7Xhxt4VzK5u3D0Chudn4=";
      speedFactor = null;
      tern = false;
      syncthingId = null;
      harmonia = false;
    };

    date = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 12;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIEzfoVKZDyiyyMiX1JRFaaTELspG25MlLNq0kI2AANTa root@date";
      radicleKey = "";
      storePublicKey = "date-store.plumj.am:1sziS/y3AiWPV8TY8pHtK3tYxiN10ujutWDNpo4O1Fg=";
      speedFactor = 4;
      tern = true;
      syncthingId = "4SWBIKJ-JMJ6LTL-CP3C6CO-FISBWXV-ZO4252C-UCNJ53C-FTEOGTG-6QOJTAI";
      harmonia = true;
    };

    kiwi = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 2;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIElcSHxI64xqUUKEY83tKyzEH+fYT5JCWn3qCqtw16af root@kiwi";
      radicleKey = "";
      storePublicKey = "kiwi-store.plumj.am:PMlO9Tv8jZf5huFRsKWBD7ejVASjUXnZS1o7xpsN5hw=";
      speedFactor = null;
      tern = false;
      syncthingId = "TRUJM4D-GDXQHWK-DPMZFYJ-BDY3HE6-VIEIB35-F2YSF3G-4IHNWZH-HSJURA2";
      harmonia = true;
    };

    lime = {
      class = "darwin";
      system = "aarch64-darwin";
      # No facter report exists for this Apple machine.
      threads = null;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIPeG5tRLj+z0LlAhH60rQuvRarHWuYE+fYMEgPvGbMrW jam@lime";
      radicleKey = "";
      storePublicKey = null;
      speedFactor = null;
      tern = false;
      syncthingId = null;
      harmonia = false;
    };

    pear = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 4;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIL2/Pg/5ohT3Dacnzjw9pvkeoQ1hEFwG5l1vRkr3v2sQ root@pear";
      radicleKey = "";
      storePublicKey = null;
      speedFactor = null;
      tern = false;
      syncthingId = null;
      harmonia = false;
    };

    plum = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 4;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBH1S3dhOYCCltqrseHc3YZFHc9XU90PsvDo7frzUGrr root@plum";
      radicleKey = "";
      storePublicKey = "plum-store.plumj.am:LBmfncp/ftlagUEZOM0NWK2tTH4fIT0Bk2WEBU48CNM=";
      speedFactor = 3;
      tern = true;
      syncthingId = "5A4RCFA-WW2UZCX-O2Z5K6T-RR7KGBF-BNLSH4G-F473CGF-VTVBQFD-3F7OBQV";
      harmonia = true;
    };

    sloe = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 12;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIK42xzC/vWHZC9SiU/8IBBd2pn7mggBYFQ8themKAic/ root@sloe";
      radicleKey = "";
      storePublicKey = "sloe-store.plumj.am:1qIquG/lWLGgyeyfFBSNuifrNevsGXFf53Bi0stcsxo=";
      speedFactor = 5;
      tern = true;
      syncthingId = "L2XEYOJ-34LP234-CTOZMSE-VHLQBOZ-JFSPKTK-H33LAML-XKDA5PU-4TYKCQI";
      harmonia = true;
    };

    yuzu = {
      class = "nixos";
      system = "x86_64-linux";
      threads = 20;
      sshKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIFDLlddona4PlORWd+QpR/7F5H46/Dic9vV23/YSrZl0 root@yuzu";
      radicleKey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICvRi9abIjDLDqiwxnsWahI7mY+vwTrg2C8UW8c30q0X";
      storePublicKey = "yuzu-store.plumj.am:rRhcZfgv1nSDQxDhgzaudcpyl/JtqoEf4QOsPble7S8=";
      speedFactor = null;
      tern = true;
      syncthingId = "R2J6HGL-FX7UB2G-55WVDS3-QD54GPO-QCQADZM-X4WUP7R-D2LOZTD-HFDIWAQ";
      harmonia = true;
    };
  };
}
