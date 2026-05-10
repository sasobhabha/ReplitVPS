{pkgs}: {
  deps = [
    pkgs.wget
    pkgs.geckodriver
    pkgs.chromedriver
    pkgs.chromium
  ];
}
