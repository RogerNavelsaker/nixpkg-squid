{
  description = "Squid egress proxy OCI image built with Nix dockerTools";
  nixConfig = {
    extra-substituters = [
      "https://cache.nixos.org"
      "https://nix-community.cachix.org"
      "https://rogernavelsaker.cachix.org"
      "https://nacosolutions.cachix.org"
    ];
    extra-trusted-public-keys = [
      "cache.nixos.org-1:6NCHdD59X431o0gWypbMrAURkbJ16ZPMQFGspcDShjY="
      "nix-community.cachix.org-1:mB9FSh9qf2dCimDSUo8Zy7bkq5CX+/rkCWyvRCYg3Fs="
      "rogernavelsaker.cachix.org-1:n1DtzMNhA9Rz4Kg3xlXOi/KceULu8VrMbs9WXyMFQNQ="
      "nacosolutions.cachix.org-1:JzCiW2CLcuLXtwOVAg3SlSK/kpqWbfSFEVenyKVUlug="
    ];
  };

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

  outputs = { self, nixpkgs }:
    let
      system = "x86_64-linux";
      pkgs = import nixpkgs { inherit system; };
      squidConf = pkgs.writeText "squid.conf" ''
        http_port 3128
        cache deny all
        pid_filename /tmp/squid.pid
        access_log stdio:/dev/stdout
        cache_log stdio:/dev/stderr
        cache_store_log none

        acl SSL_ports port 443
        acl Safe_ports port 80
        acl Safe_ports port 443
        acl CONNECT method CONNECT

        # Block private, loopback, link-local, and Tailscale CGNAT ranges (SSRF protection)
        acl localnet dst 10.0.0.0/8
        acl localnet dst 172.16.0.0/12
        acl localnet dst 192.168.0.0/16
        acl localnet dst 100.64.0.0/10
        acl localnet dst 127.0.0.0/8
        acl localnet dst 169.254.0.0/16
        acl localnet dst ::1/128
        acl localnet dst fc00::/7
        acl localnet dst fe80::/10

        http_access deny !Safe_ports
        http_access deny CONNECT !SSL_ports
        http_access deny localnet
        http_access allow all
      '';
      image = pkgs.dockerTools.buildLayeredImage {
        name = "squid";
        tag = pkgs.squid.version;
        contents = [ pkgs.squid pkgs.dockerTools.fakeNss ];

        config = {
          User = "10001:10001";
          WorkingDir = "/tmp";
          Entrypoint = [ "${pkgs.squid}/bin/squid" ];
          Cmd = [ "-N" "-f" "${squidConf}" ];
          ExposedPorts = { "3128/tcp" = { }; };
        };

        fakeRootCommands = ''
          mkdir -p ./tmp ./var/log/squid ./var/cache/squid
          chown -R 10001:10001 ./tmp ./var/log/squid ./var/cache/squid
          chmod 1777 ./tmp
        '';
      };
    in {
      packages.${system} = {
        inherit image;
        default = image;
      };
      checks.${system} = { inherit image; };
    };
}
