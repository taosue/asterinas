{
  config,
  lib,
  pkgs,
  options,
  ...
}:
let
  kernel = builtins.path {
    name = "asterinas-osdk-bin";
    path = config.aster_nixos.kernel;
  };
  initramfs = pkgs.callPackage ./initrd.nix { systemd = config.systemd.package; };
  kernelParams = [
    "PATH=/bin:/nix/var/nix/profiles/system/sw/bin"
    "earlycon"
    "loglevel=${config.aster_nixos.log-level}"
    "console=${config.aster_nixos.console}"
    "systemd.getty_auto=no"
    "root=/dev/vda2"
    "rootfstype=ext2"
    "rw"
  ];
in
{
  boot.loader.grub.enable = true;
  boot.loader.grub.configurationLimit = 1;
  boot.loader.grub.efiSupport = true;
  boot.loader.grub.device = "nodev";
  boot.loader.grub.efiInstallAsRemovable = true;
  boot.initrd.enable = false;
  boot.kernel.enable = false;
  # Hook function will be called in stage-2-init and before running systemd.
  boot.postBootCommands = ''
    echo "Executing postBootCommands..."

    # The Asterinas Makefile and build scripts run /bin/bash, which NixOS does not create.
    # /bin/sh is bash on NixOS, so a link to it is enough.
    ln -sfn sh /bin/bash

    if [ "${config.aster_nixos.disable-systemd}" = "true" ]; then
      ${config.aster_nixos.stage-2-hook}
    fi
  '';
  # Suppress error and warning messages of systemd.
  # TODO: Fix errors and warnings from systemd and remove this setting.
  environment.sessionVariables = {
    SYSTEMD_LOG_LEVEL = "crit";
  };
  system.systemBuilderCommands = ''
    echo "${lib.concatStringsSep " " kernelParams}" > $out/kernel-params
    sed -i 's_^\([[:space:]]*\)\(exec > >(tee -i /run/log/stage-2-init.log) 2>&1\)$_\1# \2_' $out/init
    if [ "${config.aster_nixos.disable-systemd}" = "true" ]; then
      sed -i 's/^[[:space:]]*echo "starting systemd..."$/# &/' $out/init
      sed -i 's/^[[:space:]]*exec \/run\/current-system\/systemd\/lib\/systemd\/systemd "$@"$/# &/' $out/init
    fi
    ln -s ${kernel} $out/kernel
    ln -s ${initramfs}/initrd $out/initrd
  '';
  system.activationScripts.modprobe = lib.mkForce "";

  nix.nixPath = [
    # `pkgs.path` is a path value, and Nix copies a path value into the store
    # whenever it is interpolated into a string. For nixpkgs, that copies the whole
    # source tree on every evaluation and makes `nixos-rebuild` on Asterinas very slow.
    # `builtins.storePath` turns `pkgs.path` into a reference to its existing store path,
    # which also keeps nixpkgs in the system closure for `<nixpkgs>` lookups.
    "nixpkgs=${builtins.storePath pkgs.path}"
  ]
  ++ builtins.filter (entry: !(lib.hasPrefix "nixpkgs=" entry)) options.nix.nixPath.default
  ++ [ "nixpkgs-overlays=/etc/nixos/overlays" ];
  nix.settings = {
    experimental-features = [
      "nix-command"
      "flakes"
    ];
    filter-syscalls = false;
    require-sigs = false;
    sandbox = false;
    # FIXME: Support Nix build users (nixbld*) and remove this setting. For detailed gaps, see
    # <https://github.com/asterinas/asterinas/issues/2672>.
    build-users-group = "";
    substituters = [ "${config.aster_nixos.substituters}" ];
    trusted-public-keys = [ "${config.aster_nixos.trusted-public-keys}" ];
  };

  # FIXME: Currently, during `nixos-rebuild`, `texinfo/install-info` encounters a `SIGBUS`.
  documentation.info.enable = false;
}
