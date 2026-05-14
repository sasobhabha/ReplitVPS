#!/bin/sh
#############################
# Linux Installation #
#############################
# Define the root directory to /home/runner.
# We can only write in /home/runner and /tmp in the runner/RDP.
ROOTFS_DIR=/home/runner
export PATH=$PATH:~/.local/usr/bin
max_retries=50
timeout=1
# Detect the machine architecture.
ARCH=$(uname -m)
# Check machine architecture to make sure it is supported.
# If not, we exit with a non-zero status code.
if [ "$ARCH" = "x86_64" ]; then
  ARCH_ALT=amd64
elif [ "$ARCH" = "aarch64" ]; then
  ARCH_ALT=arm64
else
  printf "Unsupported CPU architecture: ${ARCH}"
  exit 1
fi

# Consider installed only if both the flag AND the actual rootfs bin/sh exist.
is_installed() {
  [ -e "$ROOTFS_DIR/.installed" ] && [ -e "$ROOTFS_DIR/bin/sh" ]
}

# Download & decompress the Linux root file system if not already installed.
if ! is_installed; then
  echo "#################################################################################"
  echo "#"
  echo "# Aero Cloud VPS"
  echo "#"
  echo "# Copyright (C) 2022 - 2023, VPSFREE.ES"
  echo "#"
  echo "#"
  echo "#################################################################################"
  echo ""
  echo "* [0] Debian - "
  echo "* [1] Ubuntu - RDP Support"
  echo "* [2] Alpine - "
  read -p "Enter OS (0-3): " input
  case $input in
    0)
      wget --tries=$max_retries --timeout=$timeout --no-hsts -O /tmp/rootfs.tar.xz \
        "https://github.com/termux/proot-distro/releases/download/v3.10.0/debian-${ARCH}-pd-v3.10.0.tar.xz"
      apt download xz-utils
      deb_file=$(find $ROOTFS_DIR -name "*.deb" -type f)
      dpkg -x $deb_file ~/.local/
      rm "$deb_file"
      tar -xJf /tmp/rootfs.tar.xz -C $ROOTFS_DIR;;
    1)
      wget --tries=$max_retries --timeout=$timeout --no-hsts -O /tmp/rootfs.tar.gz \
        "http://cdimage.ubuntu.com/ubuntu-base/releases/20.04/release/ubuntu-base-20.04.4-base-${ARCH_ALT}.tar.gz"
      tar -xf /tmp/rootfs.tar.gz -C $ROOTFS_DIR;;
    2)
      wget --tries=$max_retries --timeout=$timeout --no-hsts -O /tmp/rootfs.tar.gz \
        "https://dl-cdn.alpinelinux.org/alpine/v3.18/releases/x86_64/alpine-minirootfs-3.18.3-${ARCH}.tar.gz"
      tar -xf /tmp/rootfs.tar.gz -C $ROOTFS_DIR;;
  esac
fi

################################
# Package Installation & Setup #
################################
# Download static proot binary if not already present.
if ! is_installed; then
  mkdir -p $ROOTFS_DIR/usr/local/bin
  wget --tries=$max_retries --timeout=$timeout --no-hsts \
    -O $ROOTFS_DIR/usr/local/bin/proot \
    "https://raw.githubusercontent.com/dxomg/vpsfreepterovm/main/proot-${ARCH}"
  while [ ! -s "$ROOTFS_DIR/usr/local/bin/proot" ]; do
    rm -rf $ROOTFS_DIR/usr/local/bin/proot
    wget --tries=$max_retries --timeout=$timeout --no-hsts \
      -O $ROOTFS_DIR/usr/local/bin/proot \
      "https://raw.githubusercontent.com/dxomg/vpsfreepterovm/main/proot-${ARCH}"

    if [ -s "$ROOTFS_DIR/usr/local/bin/proot" ]; then
      chmod 755 $ROOTFS_DIR/usr/local/bin/proot
      break
    fi

    chmod 755 $ROOTFS_DIR/usr/local/bin/proot
    sleep 1
  done
  chmod 755 $ROOTFS_DIR/usr/local/bin/proot
fi

# Clean-up after installation complete & finish up.
if ! is_installed; then
  # Add DNS Resolver nameservers to resolv.conf.
  printf "nameserver 1.1.1.1\nnameserver 1.0.0.1" > ${ROOTFS_DIR}/etc/resolv.conf
  # Wipe the files we downloaded into /tmp previously.
  rm -rf /tmp/rootfs.tar.xz /tmp/rootfs.tar.gz /tmp/sbin
  # Create .installed to mark successful installation.
  touch $ROOTFS_DIR/.installed
fi

# Print some useful information to the terminal before entering PRoot.
# Define color variables
BLACK='\e[0;30m'
BOLD_BLACK='\e[1;30m'
RED='\e[0;31m'
BOLD_RED='\e[1;31m'
GREEN='\e[0;32m'
BOLD_GREEN='\e[1;32m'
YELLOW='\e[0;33m'
BOLD_YELLOW='\e[1;33m'
BLUE='\e[0;34m'
BOLD_BLUE='\e[1;34m'
MAGENTA='\e[0;35m'
BOLD_MAGENTA='\e[1;35m'
CYAN='\e[0;36m'
BOLD_CYAN='\e[1;36m'
WHITE='\e[0;37m'
BOLD_WHITE='\e[1;37m'
RESET_COLOR='\e[0m'

display_header() {
  echo -e "${BOLD_MAGENTA} TeserSprise"
  echo -e "${BOLD_MAGENTA} Sub"
  echo -e "${BOLD_MAGENTA}___________________________________________________"
  echo -e " ${YELLOW}-----> System Resources <----${RESET_COLOR}"
  echo -e ""
}

display_resources() {
  echo -e " INSTALLER OS -> ${RED} $(cat /etc/os-release | grep "PRETTY_NAME" | cut -d'"' -f2) ${RESET_COLOR}"
  echo -e ""
  echo -e " CPU -> ${YELLOW} $(lscpu | grep 'Model name' | cut -d':' -f2- | sed 's/^ *//;s/ \+/ /g') ${RESET_COLOR}"
  echo -e " RAM -> ${BOLD_GREEN}${SERVER_MEMORY}MB${RESET_COLOR}"
  echo -e " PRIMARY PORT -> ${BOLD_GREEN}${SERVER_PORT}${RESET_COLOR}"
  echo -e " EXTRA PORTS -> ${BOLD_GREEN}${P_SERVER_ALLOCATION_LIMIT}${RESET_COLOR}"
  echo -e " SERVER UUID -> ${BOLD_GREEN}${P_SERVER_UUID}${RESET_COLOR}"
  echo -e " LOCATION -> ${BOLD_GREEN}${P_SERVER_LOCATION}${RESET_COLOR}"
}

display_footer() {
  echo -e "${BOLD_MAGENTA}___________________________________________________${RESET_COLOR}"
  echo -e ""
  echo -e " ${YELLOW}-----> VPS HAS STARTED <----${RESET_COLOR}"
}

clear
display_header
display_resources
display_footer

###########################
# GUI + VNC Installation  #
###########################
# Install desktop environment, browser, and VNC server inside proot if not done yet.
if [ ! -f "$ROOTFS_DIR/.gui_installed" ]; then
  echo ""
  echo "* Installing GUI, browser, and VNC server inside the container..."
  echo "* This may take several minutes on first run."
  echo ""
  $ROOTFS_DIR/usr/local/bin/proot \
    --rootfs="${ROOTFS_DIR}" \
    -0 -w "/root" -b /dev -b /sys -b /proc -b /etc/resolv.conf --kill-on-exit \
    /bin/sh -c "
      export DEBIAN_FRONTEND=noninteractive
      apt-get update -y

      # Fix desktop-file-utils post-install failing in proot by replacing
      # update-desktop-database with a no-op so dpkg can configure all packages
      mkdir -p /usr/share/applications
      if [ -f /usr/bin/update-desktop-database ]; then
        cp /usr/bin/update-desktop-database /usr/bin/update-desktop-database.real
      fi
      printf '#!/bin/sh\nexit 0\n' > /usr/bin/update-desktop-database
      chmod +x /usr/bin/update-desktop-database

      # Configure any packages that were left pending because of the above
      dpkg --configure -a 2>/dev/null || true

      # Restore the real binary
      if [ -f /usr/bin/update-desktop-database.real ]; then
        mv /usr/bin/update-desktop-database.real /usr/bin/update-desktop-database
      fi

      # Install LXDE desktop environment and VNC server
      apt-get install -y \
        lxde \
        lxde-core \
        lxappearance \
        tigervnc-standalone-server \
        tigervnc-common \
        dbus-x11 \
        xfonts-base \
        x11-xserver-utils \
        --no-install-recommends

      # Install browser
      apt-get install -y firefox --no-install-recommends 2>/dev/null || \
      apt-get install -y chromium --no-install-recommends 2>/dev/null || \
      echo '* Warning: No supported browser found in package repos.'
    "
  # Mark as installed if vncserver binary is present (dpkg config errors are non-fatal in proot)
  if [ -e "$ROOTFS_DIR/usr/bin/tigervncserver" ] || [ -e "$ROOTFS_DIR/usr/bin/vncserver" ]; then
    touch "$ROOTFS_DIR/.gui_installed"
    echo "* GUI and VNC installation complete."
  else
    echo "* Warning: VNC server binary not found — GUI installation may have failed."
  fi
fi

###########################
# VNC Server Setup        #
###########################
VNC_PORT="${SERVER_PORT:-5900}"
VNC_DISPLAY=":1"
VNC_PASSWORD="${VNC_PASSWORD:-password}"
VNC_GEOMETRY="${VNC_GEOMETRY:-1280x800}"
VNC_DEPTH="${VNC_DEPTH:-24}"

echo ""
echo "* Setting up VNC server on port ${VNC_PORT}..."
echo "* VNC Password: ${VNC_PASSWORD}"
echo "* Resolution:   ${VNC_GEOMETRY}"
echo ""

NOVNC_PORT="${NOVNC_PORT:-6080}"
NOVNC_DIR="$HOME/.local/novnc"
WEBSOCKIFY_BIN="/home/runner/workspace/.pythonlibs/bin/websockify"
CLOUDFLARED_BIN="$HOME/.local/bin/cloudflared"

$ROOTFS_DIR/usr/local/bin/proot \
  --rootfs="${ROOTFS_DIR}" \
  -0 -w "/root" -b /dev -b /sys -b /proc -b /etc/resolv.conf --kill-on-exit \
  /bin/sh -c "
    # Set up VNC password (vncpasswd -f reads one password from stdin, writes binary to stdout)
    export HOME=/root
    mkdir -p /root/.vnc
    echo '${VNC_PASSWORD}' | vncpasswd -f > /root/.vnc/passwd
    chmod 600 /root/.vnc/passwd

    # Write xstartup script to launch LXDE
    cat > /root/.vnc/xstartup << 'XSTARTUP'
#!/bin/sh
export HOME=/root
export XDG_CONFIG_HOME=/root/.config
export XDG_CACHE_HOME=/root/.cache
export XDG_DATA_HOME=/root/.local/share
mkdir -p /root/.config /root/.cache /root/.local/share
unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
export XDG_CURRENT_DESKTOP=LXDE
# Solid background immediately — no raw black X screen while DE loads
xsetroot -solid grey20
exec startlxde
XSTARTUP
    chmod +x /root/.vnc/xstartup

    # Kill any existing VNC server on this display
    vncserver -kill ${VNC_DISPLAY} 2>/dev/null || true

    # Start VNC server in background
    # -SecurityTypes VncAuth   : skip VeNCrypt so credentials are plain VncAuth
    # -BlacklistThreshold 1000 : don't blacklist IPs from repeated websockify probes
    vncserver ${VNC_DISPLAY} \
      -geometry ${VNC_GEOMETRY} \
      -depth ${VNC_DEPTH} \
      -rfbport ${VNC_PORT} \
      -localhost no \
      -SecurityTypes VncAuth \
      -BlacklistThreshold 1000 \
      -BlacklistTimeout 0

    # Keep proot alive so the VNC X server stays running
    tail -f /dev/null
  " &

PROOT_PID=$!

# Give VNC time to initialise
echo "* Waiting for VNC server to start..."
sleep 6

###########################
# noVNC + Websockify      #
###########################

# Write a minimal custom VNC viewer page (no settings-server, auto-connects)
cat > "$NOVNC_DIR/index.html" << NOVNC_INDEX
<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8">
  <title>Desktop</title>
  <style>
    * { margin: 0; padding: 0; box-sizing: border-box; }
    html, body { width: 100%; height: 100%; background: #1a1a2e; overflow: hidden; }
    #screen { width: 100vw; height: 100vh; }
    #bar { position: fixed; top: 8px; left: 50%; transform: translateX(-50%);
           background: rgba(0,0,0,.65); color: #fff; padding: 5px 16px;
           border-radius: 20px; font: 13px/1.4 sans-serif; z-index: 999;
           pointer-events: none; transition: opacity .5s; }
  </style>
</head>
<body>
  <div id="bar">Connecting...</div>
  <div id="screen"></div>
  <script type="module">
    import RFB from './core/rfb.js';
    const bar = document.getElementById('bar');
    const proto = location.protocol === 'https:' ? 'wss' : 'ws';
    const url  = proto + '://' + location.host + '/websockify';
    let rfb;
    function connect() {
      bar.style.opacity = '1';
      bar.textContent = 'Connecting…';
      rfb = new RFB(document.getElementById('screen'), url, {
        credentials: { password: '${VNC_PASSWORD}' }
      });
      rfb.scaleViewport = true;
      rfb.addEventListener('connect', () => {
        bar.textContent = 'Connected';
        setTimeout(() => { bar.style.opacity = '0'; }, 2000);
      });
      rfb.addEventListener('disconnect', () => {
        bar.style.opacity = '1';
        bar.textContent = 'Disconnected — reconnecting in 3 s…';
        setTimeout(connect, 3000);
      });
      rfb.addEventListener('credentialsrequired', () =>
        rfb.sendCredentials({ password: '${VNC_PASSWORD}' }));
    }
    connect();
  </script>
</body>
</html>
NOVNC_INDEX

echo ""
echo "* Starting noVNC/websockify on port ${NOVNC_PORT}..."
"$WEBSOCKIFY_BIN" \
  --web "$NOVNC_DIR" \
  --wrap-mode=ignore \
  "${NOVNC_PORT}" \
  "localhost:${VNC_PORT}" &

WEBSOCKIFY_PID=$!
sleep 2

###########################
# Cloudflare Tunnel       #
###########################
echo ""
echo "* Starting Cloudflare tunnel — public URL will appear below:"
echo "  (look for a line containing trycloudflare.com)"
echo ""

"$CLOUDFLARED_BIN" tunnel \
  --url "http://localhost:${NOVNC_PORT}" \
  --no-autoupdate \
  --protocol http2 \
  2>&1 | grep --line-buffered -E '(trycloudflare\.com|ERR|error)' &

CLOUDFLARED_PID=$!

# Wait for proot (keeps script alive as long as the desktop is running)
wait $PROOT_PID
