{ ... }:
{
  services.avahi = {
    enable = true;
    nssmdns4 = true; # lets glibc (and so ssh) resolve *.local names
    publish = {
      enable = true;
      addresses = true; # announces <hostname>.local to other machines
    };
  };
}
