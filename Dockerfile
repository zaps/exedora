FROM docker.io/chromedp/headless-shell:stable AS chrome

FROM docker.io/fedora:43

SHELL ["/bin/bash", "-euxo", "pipefail", "-c"]

RUN dnf -y upgrade && \
    dnf -y install \
        ca-certificates curl wget jq ripgrep \
        git sqlite vim-enhanced neovim lsof iproute less \
        nginx make python3-pip python-unversioned-command tree net-tools \
        file gcc gcc-c++ pipx psmisc sudo socat \
        openssh-server openssh-clients iputils nmap-ncat \
        libcap util-linux rsync unzip \
        man-db man-pages \
        systemd systemd-udev \
        atop btop iotop ncdu \
        glib2 nss libX11 libXcomposite libXdamage libXext libXi libXrandr mesa-libgbm gtk3 \
        google-noto-emoji-color-fonts google-noto-sans-fonts google-noto-serif-fonts \
        ImageMagick ffmpeg bubblewrap \
        gh dbus-daemon dnf-plugins-core \
        hostname findutils which procps-ng shadow-utils tar gzip && \
    dnf config-manager addrepo --from-repofile=https://download.docker.com/linux/fedora/docker-ce.repo && \
    dnf -y install \
        docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin && \
    setcap cap_net_raw=+ep /usr/bin/ping && \
    pipx install mitmproxy && \
    fc-cache -f -v && \
    dnf clean all

RUN curl -fsSL https://tailscale.com/install.sh | sh

RUN ARCH=$(uname -m) && \
    case "${ARCH}" in \
        x86_64) GO_ARCH="amd64" ;; \
        aarch64|arm64) GO_ARCH="arm64" ;; \
        *) echo "Unsupported architecture: ${ARCH}" && exit 1 ;; \
    esac && \
    GO_VERSION=$(curl -fsSL 'https://go.dev/dl/?mode=json' | jq -r '.[0].version') && \
    curl -fsSL "https://go.dev/dl/${GO_VERSION}.linux-${GO_ARCH}.tar.gz" | tar -xzC /usr/local && \
    ln -s /usr/local/go/bin/go /usr/local/bin/go && \
    ln -s /usr/local/go/bin/gofmt /usr/local/bin/gofmt

RUN curl -LsSf https://astral.sh/uv/install.sh | env UV_INSTALL_DIR=/usr/local/bin sh

RUN mkdir -p /var/lib/systemd/linger && \
    groupadd -g 1000 exedev && \
    useradd -m -u 1000 -g exedev -G wheel exedev && \
    getent group docker >/dev/null || groupadd docker && \
    usermod -aG docker exedev && \
    touch /var/lib/systemd/linger/exedev && \
    printf '%%wheel ALL=(ALL) NOPASSWD: ALL\n' >/etc/sudoers.d/00-wheel-nopasswd && \
    printf 'Defaults:exedev verifypw=any\n' >/etc/sudoers.d/01-exedev && \
    chmod 0440 /etc/sudoers.d/00-wheel-nopasswd /etc/sudoers.d/01-exedev

RUN rm -f \
        /etc/systemd/system/multi-user.target.wants/getty.target \
        /etc/systemd/system/multi-user.target.wants/sshd.service \
        /etc/systemd/system/multi-user.target.wants/docker.service \
        /etc/systemd/system/multi-user.target.wants/containerd.service || true && \
    systemctl mask \
        getty.target \
        systemd-firstboot.service \
        systemd-hwdb-update.service \
        systemd-modules-load.service \
        systemd-random-seed.service \
        systemd-remount-fs.service \
        systemd-resolved.service \
        systemd-sysusers.service \
        systemd-udevd.service \
        systemd-udevd-control.service \
        systemd-udevd-kernel.service \
        systemd-udev-trigger.service \
        systemd-udev-settle.service \
        systemd-update-utmp.service \
        dnf-makecache.timer \
        sshd.service \
        sshd.socket \
        getty@.service || true && \
    systemctl disable \
        docker.service \
        containerd.service \
        nginx.service \
        tailscaled.service \
        sshd.service \
        sshd.socket \
        getty.target \
        getty@.service || true && \
    mkdir -p /etc/systemd/system.conf.d && \
    printf '%s\n' \
        '[Manager]' \
        'LogLevel=info' \
        'LogTarget=console' \
        'SystemCallArchitectures=native' \
        'DefaultOOMPolicy=continue' \
        >/etc/systemd/system.conf.d/container-overrides.conf && \
    mkdir -p /etc/systemd/journald.conf.d && \
    printf '%s\n' \
        '[Journal]' \
        'Storage=persistent' \
        >/etc/systemd/journald.conf.d/persistent.conf && \
    systemctl set-default multi-user.target

ENV EXEDORA=1

COPY --from=chrome /headless-shell /headless-shell
ENV PATH="/usr/local/bin:/headless-shell:${PATH}"

RUN mkdir -p /home/exedev/.config/shelley /home/exedev/.claude /home/exedev/.codex /home/exedev/.pi && \
    chown -R exedev:exedev /home/exedev

USER exedev
WORKDIR /home/exedev

RUN echo 'export PATH="$HOME/.local/bin:$PATH"' >> /home/exedev/.bashrc && \
    echo 'export XDG_RUNTIME_DIR="/run/user/$(id -u)"' >> /home/exedev/.bashrc && \
    echo 'export XDG_RUNTIME_DIR="/run/user/$(id -u)"' >> /home/exedev/.profile && \
    git config --global init.defaultBranch main

USER root

RUN rm -f /etc/motd && touch /home/exedev/.hushlogin && chown exedev:exedev /home/exedev/.hushlogin

COPY motd-snippet.bash /tmp/motd-snippet.bash
RUN cat /tmp/motd-snippet.bash >> /home/exedev/.bashrc && rm /tmp/motd-snippet.bash

COPY shelley.socket /etc/systemd/system/shelley.socket
COPY shelley.service /etc/systemd/system/shelley.service
RUN chmod 0644 /etc/systemd/system/shelley.socket /etc/systemd/system/shelley.service && \
    systemctl enable shelley.socket

COPY exe-setup.service /etc/systemd/system/exe-setup.service
RUN chmod 0644 /etc/systemd/system/exe-setup.service && \
    systemctl enable exe-setup.service

COPY init-wrapper.sh /usr/local/bin/init
RUN chmod 0755 /usr/local/bin/init

RUN ARCH=$(uname -m) && \
    case "${ARCH}" in \
        x86_64) CODEX_ARCH="x86_64-unknown-linux-musl" ;; \
        aarch64|arm64) CODEX_ARCH="aarch64-unknown-linux-musl" ;; \
        *) echo "Unsupported architecture: ${ARCH}" && exit 1 ;; \
    esac && \
    CODEX_VERSION=$(curl -fsSL https://api.github.com/repos/openai/codex/releases/latest | jq -r '.tag_name') && \
    curl -fsSL "https://github.com/openai/codex/releases/download/${CODEX_VERSION}/codex-${CODEX_ARCH}.tar.gz" | \
        tar -xzC /usr/local/bin && \
    mv "/usr/local/bin/codex-${CODEX_ARCH}" /usr/local/bin/codex && \
    chmod +x /usr/local/bin/codex

COPY AGENTS.md /home/exedev/.config/shelley/AGENTS.md
RUN chown exedev:exedev /home/exedev/.config/shelley/AGENTS.md && \
    ln -s /home/exedev/.config/shelley/AGENTS.md /home/exedev/.claude/CLAUDE.md && \
    ln -s /home/exedev/.config/shelley/AGENTS.md /home/exedev/.codex/AGENTS.md && \
    ln -s /home/exedev/.config/shelley/AGENTS.md /home/exedev/.pi/AGENTS.md

RUN mkdir -p /home/exedev/.local/bin && \
    ARCH=$(uname -m | sed 's/x86_64/x64/;s/aarch64/arm64/') && \
    PLATFORM="linux-${ARCH}" && \
    STABLE_VERSION=$(curl -fsSL https://storage.googleapis.com/claude-code-dist-86c565f3-f756-42ad-8dfa-d59b1c096819/claude-code-releases/stable) && \
    EXPECTED_HASH=$(curl -fsSL "https://storage.googleapis.com/claude-code-dist-86c565f3-f756-42ad-8dfa-d59b1c096819/claude-code-releases/${STABLE_VERSION}/manifest.json" | jq -r ".platforms[\"${PLATFORM}\"].checksum") && \
    curl -fsSL "https://storage.googleapis.com/claude-code-dist-86c565f3-f756-42ad-8dfa-d59b1c096819/claude-code-releases/${STABLE_VERSION}/${PLATFORM}/claude" -o /home/exedev/.local/bin/claude && \
    echo "${EXPECTED_HASH}  /home/exedev/.local/bin/claude" | sha256sum -c - && \
    chmod +x /home/exedev/.local/bin/claude && \
    chown -R exedev:exedev /home/exedev/.local && \
    ln -s /home/exedev/.local/bin/claude /usr/local/bin/claude

ARG PI_VERSION=
RUN ARCH=$(uname -m | sed 's/x86_64/x64/;s/aarch64/arm64/') && \
    if [ -z "${PI_VERSION}" ]; then \
        PI_VERSION=$(curl -fsSL https://api.github.com/repos/badlogic/pi-mono/releases/latest | jq -r '.tag_name'); \
    fi && \
    curl -fsSL "https://github.com/badlogic/pi-mono/releases/download/${PI_VERSION}/pi-linux-${ARCH}.tar.gz" | \
        tar xz -C /home/exedev/.local/ && \
    ln -s /home/exedev/.local/pi/pi /home/exedev/.local/bin/pi && \
    chown -R exedev:exedev /home/exedev/.local/pi && \
    ln -s /home/exedev/.local/bin/pi /usr/local/bin/pi

COPY pi-extension/ /home/exedev/.pi/agent/extensions/exe-dev/
RUN chown -R exedev:exedev /home/exedev/.pi/agent

COPY nginx.conf /etc/nginx/conf.d/default.conf
COPY index.html /usr/share/nginx/html/index.html
RUN chmod 0644 /usr/share/nginx/html/index.html

COPY xterm-ghostty.terminfo /tmp/xterm-ghostty.terminfo
RUN tic -x - < /tmp/xterm-ghostty.terminfo && rm /tmp/xterm-ghostty.terminfo

EXPOSE 8000 9999

LABEL "exe.dev/login-user"="exedev"
CMD ["/usr/local/bin/init"]
