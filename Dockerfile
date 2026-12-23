FROM ubuntu:24.04
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  python3-pyqt6 python3-pyqt6.qtquick python3-pyqt6.qtmultimedia \
  qml6-module-qtquick qml6-module-qtquick-window qml6-module-qtwayland-compositor \
  qml6-module-qtqml-workerscript qml6-module-qtmultimedia qt6-wayland libqt6svg6 \
  qt6-shader-baker qt6-declarative-dev-tools libqt6opengl6t64 libgl1-mesa-dri \
  python3-gi python3-gst-1.0 gir1.2-gst-plugins-base-1.0 libcamera-ipa gstreamer1.0-libcamera \
  gstreamer1.0-plugins-good gstreamer1.0-libav gstreamer1.0-pulseaudio pulseaudio \
  dbus-user-session ca-certificates tzdata fonts-dejavu-core \
  xvfb tigervnc-standalone-server novnc websockify libxcb-cursor0 libxkbcommon-x11-0 libxcb-icccm4 \
  libxcb-keysyms1 libxcb-shape0 && rm -rf /var/lib/apt/lists/*
# Xvfb accepts shared-memory Wayland clients. EGL display binding needs a native display.
RUN mv /usr/lib/*/qt6/plugins/wayland-graphics-integration-server /opt/wayland-native-plugins \
  && rm -f /usr/share/applications/pulseaudio.desktop \
  && useradd -m beyondos && ln -s /home/beyondos /home/aurora && ln -s /opt/beyondos /opt/aurora && install -d -m 1777 /tmp/.X11-unix \
  && install -d -o beyondos -g beyondos /home/beyondos/Music /home/beyondos/Pictures /home/beyondos/Documents \
       /home/beyondos/Downloads /home/beyondos/Videos
# Programas de Linux para la vista de PC. Firefox sale del repositorio de Mozilla (el de Ubuntu es un snap).
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends curl ca-certificates \
  && install -d /etc/apt/keyrings \
  && curl -fsSL https://packages.mozilla.org/apt/repo-signing-key.gpg -o /etc/apt/keyrings/packages.mozilla.org.asc \
  && echo "deb [signed-by=/etc/apt/keyrings/packages.mozilla.org.asc] https://packages.mozilla.org/apt mozilla main" > /etc/apt/sources.list.d/mozilla.list \
  && printf 'Package: firefox*\nPin: origin packages.mozilla.org\nPin-Priority: 1000\n' > /etc/apt/preferences.d/mozilla \
  && apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    firefox pcmanfm mousepad lxterminal gnome-calculator papirus-icon-theme \
  && rm -f /usr/share/applications/footclient.desktop /usr/share/applications/foot-server.desktop \
  && rm -rf /var/lib/apt/lists/*
# Teclado de Firefox (ver tools/firefox-keyboard.c).
COPY tools/firefox-keyboard.c /tmp/
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends gcc libc6-dev \
  && gcc -shared -fPIC -O2 -o /usr/local/lib/beyondos-firefox.so /tmp/firefox-keyboard.c -ldl -l:libwayland-client.so.0 \
  && apt-get purge -y --auto-remove gcc libc6-dev && rm -rf /var/lib/apt/lists/* /tmp/firefox-keyboard.c
# Programas de Windows (Wine), igual que en la imagen de PC.
RUN if [ "$(dpkg --print-architecture)" = amd64 ]; then dpkg --add-architecture i386 && apt-get update \
  && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends wine wine64 wine32:i386 fonts-wine xwayland x11-common \
       libgl1:i386 libgl1-mesa-dri:i386 curl ca-certificates && rm -rf /var/lib/apt/lists/*; fi
WORKDIR /opt/beyondos
COPY requirements-ml.txt requirements-whatsapp.txt ./
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
  python3-venv python3-pil python3-numpy python3-reportlab python3-cryptography libmagic1t64 \
  ffmpeg tesseract-ocr tesseract-ocr-spa tesseract-ocr-eng pulseaudio-utils \
  && rm -rf /var/lib/apt/lists/* \
  && python3 -m venv --system-site-packages /opt/beyond-env \
  && /opt/beyond-env/bin/python -m pip install --no-cache-dir -r requirements-ml.txt -r requirements-whatsapp.txt \
  && /opt/beyond-env/bin/python -c 'from neonize import NewClient; import segno'
ENV PATH="/opt/beyond-env/bin:${PATH}"
RUN python -m pip install --no-cache-dir aiohttp==3.14.5
RUN apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
    qt6-image-formats-plugins curl fonts-noto-color-emoji && rm -rf /var/lib/apt/lists/*
COPY . .
RUN sh tools/wine-setup.sh
RUN sh bake.sh && python3 -m compileall -q . \
  && for source in *.qml BeyondUI/*.qml desktop/*.qml apps/*.qml apps/*.js; do \
       /usr/lib/qt6/libexec/qmlcachegen --only-bytecode -o /tmp/check.qmlc "$source" || exit 1; \
     done && rm -f /tmp/check.qmlc && chmod -R a+rX /opt/beyondos
USER beyondos
ENV LANG=C.UTF-8
EXPOSE 6080
# Falla solo si el gateway no acepta conexiones (en modo remoto responde 403, y eso cuenta como vivo).
HEALTHCHECK --interval=30s --timeout=5s --start-period=20s CMD curl -s -o /dev/null http://127.0.0.1:6080/ || exit 1
CMD ["sh", "/opt/beyondos/start-web.sh"]
