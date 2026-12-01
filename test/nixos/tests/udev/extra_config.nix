{ pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    coreutils
    gawk
    gnugrep
  ];
}
