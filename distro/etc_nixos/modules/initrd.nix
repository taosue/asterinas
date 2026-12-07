# SPDX-License-Identifier: MPL-2.0

# The fstab generator turns root= into sysroot.mount and its device dependency.
{
  pkgs,
  lib,
  systemd,
}:
let
  units = pkgs.runCommand "aster-initrd-units" { } ''
    mkdir -p "$out/sysinit.target.wants"
    units=${systemd}/example/systemd/system

    # Make the packaged targets and the services and sockets used during stage 1 available to PID 1.
    ln -st "$out" "$units"/*.target "$units"/initrd-*.service \
      "$units"/systemd-udev*.service "$units"/systemd-udevd-*.socket "$units"/systemd-tmpfiles-setup-dev.service

    # Start PID 1 at initrd.target so it mounts the real root and switches to it.
    ln -sfn initrd.target "$out/default.target"

    # Have sysinit.target apply tmpfiles rules under /dev and trigger udev events for existing devices.
    ln -st "$out/sysinit.target.wants" ../systemd-tmpfiles-setup-dev.service ../systemd-udev-trigger.service
  '';
  files = {
    "/init" = "${systemd}/lib/systemd/systemd";
    "/bin" = "${pkgs.busybox}/bin";
    "/usr/bin" = "${systemd}/bin";
    "/etc/initrd-release" = pkgs.writeText "initrd-release" "ID=asterinas\n";
    # Send service output to the console because the initrd runs without journald.
    "/etc/systemd/system.conf" = pkgs.writeText "system.conf" ''
      [Manager]
      DefaultStandardOutput=tty
    '';
    "/etc/systemd/system" = units;
    # Stage 2 applies user and group ownership when it coldplugs devices again.
    "/etc/udev/udev.conf" = pkgs.writeText "udev.conf" "resolve_names=never\n";
    "/etc/udev/rules.d" = "${systemd}/lib/udev/rules.d";
    # Let programs open /dev/ptmx to allocate a pseudoterminal from the devpts mount.
    "/etc/tmpfiles.d/ptmx.conf" = pkgs.writeText "ptmx.conf" "L /dev/ptmx - - - - pts/ptmx\n";
  };
in
pkgs.makeInitrd {
  contents = lib.mapAttrsToList (symlink: object: { inherit symlink object; }) files;
}
