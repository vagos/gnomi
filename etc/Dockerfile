FROM archlinux:latest

RUN pacman -Syu --noconfirm sudo zsh
RUN useradd -m -G wheel -s /bin/zsh user && echo "user ALL=(ALL) NOPASSWD: ALL" >> /etc/sudoers
USER user
WORKDIR /home/user
COPY gnomi.sh .
RUN set -o pipefail; sudo bash gnomi.sh 2>&1 | tee /tmp/gnomi.log && ! grep "Might have failed" /tmp/gnomi.log
