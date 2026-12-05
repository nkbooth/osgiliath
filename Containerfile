FROM ghcr.io/ublue-os/ucore:stable

# Add 1Password RPM repo and import its signing key
COPY 1password.repo /etc/yum.repos.d/1password.repo
RUN rpm --import https://downloads.1password.com/linux/keys/1password.asc

# Layer packages into the image (tailscale and vdirsyncer are in Fedora repos)
RUN dnf5 install -y \
    tailscale \
    1password-cli \
    vdirsyncer \
    git && \
    dnf5 clean all && \
    rm -rf /var/log/dnf5.log /var/cache/libdnf5 /var/lib/dnf /run/dnf

# Offsite DR backup (github.com/nkbooth/homelab-backup). rustic is pinned by
# version and digest in lockstep with that repo, so a backup tool upgrade is a
# deliberate edit. The units and homelab-backup-pre are vendored under files/;
# the secret profile (/etc/rustic/backup.toml) and the dump hooks are deployed
# per host and never baked in. The hooks need sqlite3, which ucore ships.
RUN RUSTIC_VERSION=0.11.4 && \
    RUSTIC_SHA256=628b26785f3787fa1d52e61b3289493f483230a1ed6e86a84ae9c76d7a41a81e && \
    curl -fsSL --retry 5 --retry-all-errors --retry-delay 5 -o /tmp/rustic.tgz \
      "https://github.com/rustic-rs/rustic/releases/download/v${RUSTIC_VERSION}/rustic-v${RUSTIC_VERSION}-x86_64-unknown-linux-musl.tar.gz" && \
    echo "${RUSTIC_SHA256}  /tmp/rustic.tgz" | sha256sum -c - && \
    tar -xzf /tmp/rustic.tgz -C /usr/bin rustic && \
    rm /tmp/rustic.tgz && \
    test "$(/usr/bin/rustic --version)" = "rustic v${RUSTIC_VERSION}" && \
    test -x /usr/bin/sqlite3

COPY files/usr/ /usr/

# The timer fails loudly until /etc/rustic/backup.toml is deployed, which is
# intended: a silently skipped backup is worse than a red unit.
RUN systemctl enable homelab-backup.timer && \
    test -x /usr/bin/homelab-backup-pre && \
    bootc container lint
