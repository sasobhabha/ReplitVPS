#! /bin/sh

# Linux Installation #

ROOTFS_DIR=/home/runner
export PATH=$PATH:~/.local/usr/bin
max_retries=50
timeout=1

ARCH=$(uname -m)

if [ "$ARCH" = "x86_64" ]; then
    ARCH_ALT=amd64
elif [ "$ARCH" = "aarch64" ]; then
    ARCH_ALT=arm64
else
    printf "Unsupported CPU architecture: ${ARCH}"
    exit 1
fi

is_installed() {
    [ -e "$ROOTFS_DIR/.installed" ] && [ -e "$ROOTFS_DIR/bin/sh" ]
}

if ! is_installed; then
    echo
    echo "# BhaVPS"
    echo
    echo "* [0] Debian"
    echo "* [1] Ubuntu - RDP Support"
    echo "* [2] Alpine"
    read -p "Enter OS (0-3): " input

    case $input in
        0)
            wget --tries=$max_retries --timeout=$timeout --no-hsts -O /tmp/rootfs.tar.xz \
"https://github.com/termux/proot-distro/releases/download/v3.10.0/debian-${ARCH}-pd-v3.10.0.tar.xz"

            apt download xz-utils
            deb_file=$(find $ROOTFS_DIR -name "*.deb" -type f)
            dpkg -x $deb_file ~/.local/
            rm "$deb_file"
            tar -xJf /tmp/rootfs.tar.xz -C $ROOTFS_DIR
        ;;
        1)
            wget --tries=$max_retries --timeout=$timeout --no-hsts -O /tmp/rootfs.tar.gz \
"http://cdimage.ubuntu.com/ubuntu-base/releases/20.04/release/ubuntu-base-20.04.4-base-${ARCH_ALT}.tar.gz"
            tar -xf /tmp/rootfs.tar.gz -C $ROOTFS_DIR
        ;;
        2)
            wget --tries=$max_retries --timeout=$timeout --no-hsts -O /tmp/rootfs.tar.gz \
"https://dl-cdn.alpinelinux.org/alpine/v3.18/releases/${ARCH}/alpine-minirootfs-3.18.3-${ARCH}.tar.gz"
            tar -xf /tmp/rootfs.tar.gz -C $ROOTFS_DIR
        ;;
    esac
fi

# Package Installation & Setup #

if ! is_installed; then
    mkdir -p $ROOTFS_DIR/usr/local/bin
    wget --tries=$max_retries --timeout=$timeout --no-hsts \
-O $ROOTFS_DIR/usr/local/bin/proot \
"https://raw.githubusercontent.com/dxomg/vpsfreepterovm/main/proot-${ARCH}"

    chmod 755 $ROOTFS_DIR/usr/local/bin/proot

    printf "nameserver 1.1.1.1\nnameserver 1.0.0.1" > ${ROOTFS_DIR}/etc/resolv.conf
    rm -rf /tmp/rootfs.tar.xz /tmp/rootfs.tar.gz /tmp/sbin
    touch $ROOTFS_DIR/.installed
fi

# GUI + VNC Installation #

if [ ! -f "$ROOTFS_DIR/.gui_installed" ]; then
    echo ""
    echo "* Installing GUI, browser, and VNC server inside the container ..."
    echo "* This may take several minutes on first run."
    echo ""

    $ROOTFS_DIR/usr/local/bin/proot \
        --rootfs="$ROOTFS_DIR" \
        -0 -w "/root" -b /dev -b /sys -b /proc -b /etc/resolv.conf --kill-on-exit \
/bin/sh -c "
export DEBIAN_FRONTEND=noninteractive
apt-get update -y

mkdir -p /usr/share/applications
if [ -f /usr/bin/update-desktop-database ]; then
    cp /usr/bin/update-desktop-database /usr/bin/update-desktop-database.real
fi
printf '#!/bin/sh\nexit 0\n' > /usr/bin/update-desktop-database
chmod +x /usr/bin/update-desktop-database

dpkg --configure -a 2>/dev/null || true

if [ -f /usr/bin/update-desktop-database.real ]; then
    mv /usr/bin/update-desktop-database.real /usr/bin/update-desktop-database
fi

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

apt-get install -y firefox --no-install-recommends 2>/dev/null || true
apt-get install -y chromium --no-install-recommends 2>/dev/null || true

# -------------------------------
# PATCH: WEBGL + MESA + VIRGL
# -------------------------------
apt-get install -y \
mesa-utils \
mesa-utils-extra \
libgl1-mesa-dri \
libgl1-mesa-glx \
libgles2 \
libegl1 \
libosmesa6 \
virglrenderer1 \
mesa-vulkan-drivers \
--no-install-recommends

# -------------------------------
# PATCH: AUDIO (PULSEAUDIO)
# -------------------------------
apt-get install -y pulseaudio pulseaudio-utils --no-install-recommends

mkdir -p /root/.config/pulse
cat > /root/.config/pulse/default.pa << 'EOF'
load-module module-native-protocol-tcp auth-ip-acl=127.0.0.1 auth-anonymous=1
load-module module-always-sink
EOF

# -------------------------------
# PATCH: WEBRTC AUDIO FORWARDER
# -------------------------------
apt-get install -y ffmpeg icecast2 --no-install-recommends || true

if [ -f /etc/icecast2/icecast.xml ]; then
    sed -i 's/<source-password>.*<\/source-password>/<source-password>password<\/source-password>/g' /etc/icecast2/icecast.xml
    sed -i 's/<relay-password>.*<\/relay-password>/<relay-password>password<\/relay-password>/g' /etc/icecast2/icecast.xml
fi

if [ -e /usr/bin/tigervncserver ] || [ -e /usr/bin/vncserver ]; then
    touch $ROOTFS_DIR/.gui_installed
    echo '* GUI and VNC installation complete.'
else
    echo '* Warning: VNC server binary not found.'
fi
"
fi

# VNC Server Setup #

VNC_PORT="${SERVER_PORT:-5901}"
VNC_DISPLAY=":1"
VNC_PASSWORD="${VNC_PASSWORD:-password}"
VNC_GEOMETRY="${VNC_GEOMETRY:-1280x800}"
VNC_DEPTH="${VNC_DEPTH:-24}"

NOVNC_PORT="${NOVNC_PORT:-6080}"
NOVNC_DIR="$HOME/.local/novnc"
WEBSOCKIFY_BIN="/home/runner/workspace/.pythonlibs/bin/websockify"
CLOUDFLARED_BIN="$HOME/.local/bin/cloudflared"

mkdir -p "$NOVNC_DIR"

# Clone noVNC if missing
if [ ! -d "$NOVNC_DIR/core" ]; then
    git clone https://github.com/novnc/noVNC.git "$NOVNC_DIR"
fi

# Install cloudflared (x86_64)
if [ ! -f "$CLOUDFLARED_BIN" ]; then
    mkdir -p "$HOME/.local/bin"
    wget -O "$CLOUDFLARED_BIN" \
"https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64"
    chmod +x "$CLOUDFLARED_BIN"
fi

# Write custom noVNC index.html
cat > "$NOVNC_DIR/index.html" << 'NOVNC_INDEX'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Desktop</title>
<style>
html, body { width: 100%; height: 100%; margin: 0; background: #1a1a2e; overflow: hidden; }
#screen { width: 100vw; height: 100vh; }
#bar { position: fixed; top: 8px; left: 50%; transform: translateX(-50%);
background: rgba(0,0,0,.65); color: #fff; padding: 5px 16px;
border-radius: 20px; font: 13px sans-serif; z-index: 999; }
</style>
</head>
<body>
<div id="bar">Connecting...</div>
<div id="screen"></div>

<!-- PATCH: AUDIO STREAM -->
<audio id="audio" autoplay controls src="/audio"></audio>

<script type="module">
import RFB from './core/rfb.js';
const bar = document.getElementById('bar');
const proto = location.protocol === 'https:' ? 'wss' : 'ws';
const url = proto + '://' + location.host + '/websockify';

let rfb;
function connect() {
    bar.textContent = 'Connecting...';
    rfb = new RFB(document.getElementById('screen'), url, {
        credentials: { password: 'password' }
    });
    rfb.scaleViewport = true;
    rfb.addEventListener('connect', () => {
        bar.textContent = 'Connected';
        setTimeout(() => bar.style.opacity = '0', 2000);
    });
    rfb.addEventListener('disconnect', () => {
        bar.style.opacity = '1';
        bar.textContent = 'Disconnected - reconnecting...';
        setTimeout(connect, 3000);
    });
}
connect();
</script>
</body>
</html>
NOVNC_INDEX

# Start VNC inside PRoot
$ROOTFS_DIR/usr/local/bin/proot \
    --rootfs="$ROOTFS_DIR" \
    -0 -w "/root" -b /dev -b /sys -b /proc -b /etc/resolv.conf --kill-on-exit \
/bin/sh -c "
export HOME=/root

# -------------------------------
# PATCH: START PULSEAUDIO
# -------------------------------
pulseaudio --start --exit-idle-time=-1 || true

# -------------------------------
# PATCH: START ICECAST
# -------------------------------
service icecast2 start || true

# -------------------------------
# PATCH: START WEBRTC AUDIO STREAM
# -------------------------------
ffmpeg -f pulse -i default -ac 2 -ar 44100 \
    -f ogg -content_type audio/ogg \
    icecast://source:password@localhost:8000/audio \
    >/dev/null 2>&1 &

mkdir -p /root/.vnc
echo '${VNC_PASSWORD}' | vncpasswd -f > /root/.vnc/passwd
chmod 600 /root/.vnc/passwd

cat > /root/.vnc/xstartup << 'XSTARTUP'
#!/bin/sh
export HOME=/root
unset SESSION_MANAGER
unset DBUS_SESSION_BUS_ADDRESS
xsetroot -solid grey20

# PATCH: CHROMIUM WEBGL FLAGS
chromium --use-gl=egl --ignore-gpu-blocklist --enable-webgl --disable-software-rasterizer &

exec startlxde
XSTARTUP
chmod +x /root/.vnc/xstartup

vncserver -kill ${VNC_DISPLAY} 2>/dev/null || true

vncserver ${VNC_DISPLAY} \
    -geometry ${VNC_GEOMETRY} \
    -depth ${VNC_DEPTH} \
    -rfbport ${VNC_PORT} \
    -localhost no \
    -SecurityTypes VncAuth \
    -BlacklistThreshold 1000 \
    -BlacklistTimeout 0

tail -f /dev/null
" &

PROOT_PID=$!
sleep 6

# Start noVNC / websockify
"$WEBSOCKIFY_BIN" \
    --web "$NOVNC_DIR" \
    --wrap-mode=ignore \
    "$NOVNC_PORT" \
    "localhost:$VNC_PORT" &

WEBSOCKIFY_PID=$!
sleep 2

# Start Cloudflare Tunnel (ALWAYS prints URL)
echo ""
echo "* Starting Cloudflare tunnel — waiting for public URL..."
echo ""

"$CLOUDFLARED_BIN" tunnel \
    --url "http://localhost:$NOVNC_PORT" \
    --no-autoupdate \
    --protocol http2 \
2>&1 | while IFS= read -r line; do
    echo "$line"
    case "$line" in
        *trycloudflare.com*)
            echo ""
            echo "=============================================="
            echo " PUBLIC URL:"
            echo " $line"
            echo "=============================================="
            echo ""
        ;;
    esac
done &

CLOUDFLARED_PID=$!

wait $PROOT_PID
