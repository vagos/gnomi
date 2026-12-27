FROM archlinux:latest

RUN pacman -Syu --noconfirm sudo zsh
RUN useradd -m -G wheel -s /bin/zsh user && echo "user ALL=(ALL) NOPASSWD: ALL" >> /etc/sudoers
USER user
WORKDIR /home/user
COPY gnomi.sh programs.csv ./
RUN sudo bash gnomi.sh -p programs.csv || { cat /tmp/gnomi.log; exit 1; }
