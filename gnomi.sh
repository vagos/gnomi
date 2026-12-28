#!/bin/bash

script_version="0.1"
script_name="gnomi"

function usage ()
{
    echo "Usage: $0 [options]

    Options:
    -h  Display this message
    -v  Display script version
    -p  Set a .csv file to install programs from
    -d  Set a repository to install dotfiles from"
}

#-----------------------------------------------------------------------
#  Handle command line arguments
#-----------------------------------------------------------------------

while getopts ":p:d:hv" opt; do
  case ${opt} in

    h) usage; exit 0 ;;
    v) echo "$0 $script_version"; exit 0 ;;
    d) dotfilesrepo=${OPTARG} ;;
    p) prgrmsfile=${OPTARG}; [ -f "$prgrmsfile" ] && prgrmsfile=$(realpath "$prgrmsfile") ;;
    :) echo -e "\nOption -$OPTARG needs a value\n"; usage; exit 1 ;;
    \?) echo -e "\nOption does not exist : ($OPTARG)\n"; usage && exit 1 ;;

  esac
done

[ -z "$dotfilesrepo" ] && dotfilesrepo="https://github.com/vagos/.dotfiles.git"
[ -z "$prgrmsfile"   ] && prgrmsfile="https://raw.githubusercontent.com/vagos/gnomi/main/programs.csv"
aurhelper="yay"
logfile="/tmp/$script_name.log"

#-----------------------------------------------------------------------
#  Utility functions
#-----------------------------------------------------------------------

installpkg() { pacman --noconfirm --needed -S "$1" &>> "$logfile"; }

error() { printf "%s\n" "$1" >&2; exit 1; }

welcome() 
{
  clear
  printf "Welcome!\n"
  printf "This is the %s installer script!\nEnjoy the installation!\n\n-Vagos Lamprou\n\n\n" "$script_name"
}

basicinstall()
{
  echo "Installing the bare basics first..."
  for pkg in curl base-devel git zsh; do
    echo "Installing $pkg"
    installpkg $pkg
  done
}

refreshkeyrings()
{
  echo "Refreshing Arch Keyring"
  grep -q "^\[multilib\]" /etc/pacman.conf || printf "\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n" >> /etc/pacman.conf
  pacman --noconfirm --needed -Sy archlinux-keyring &>> "$logfile" || error "Failed to refresh the keyring."
  pacman --noconfirm -Su &>> "$logfile" || error "Failed to upgrade the system."
}

gitinstall()
{
   error "Not implemented."
}

aurhelperinstall()
{
  sudo -u "$name" "$aurhelper" -S --noconfirm "$1" &>> "$logfile"
  pacman -Qq | grep -q "^$1$" || error "Failed to install $1."
}

pipinstall()
{
  [ -x "$(command -v "pipx")" ] || installpkg "python-pipx"
  sudo -u "$name" -H pipx install "$1" &>> "$logfile" || error "Failed to install $1."
}

manualinstall()
{
  sudo -u "$name" mkdir -p "$srcdir"
  sudo -u "$name" git clone --depth 1 "https://aur.archlinux.org/$1.git" "$srcdir/$1" &>> "$logfile"
  cd "$srcdir/$1" || error "Couldn't change to $1 directory"

  sudo -u "$name" makepkg --noconfirm -si &>> "$logfile" || return 1
}

installprograms() # Install all the programs in the programs file
{
  ( [ -f "$prgrmsfile" ] && sed "/^#/d" < "$prgrmsfile" > /tmp/programs.csv ) || curl -sL "$prgrmsfile" | sed "/^#/d" > /tmp/programs.csv
  nprgrms=$(wc -l < /tmp/programs.csv) # number of programs to install

  while IFS=, read -r tag program comment; do
    n=$((n+1))

    echo "Installing: $program: $comment ($n of $nprgrms)"

    case "$tag" in 
      "P") pipinstall "$program" ;;
      *) aurhelperinstall "$program"   ;;
    esac

  done < /tmp/programs.csv
}

installdotfiles() # Install dotfiles with stow
{
  echo "Installing dotfiles..."
  branch="$2"
  [ -z "$branch" ] && branch="main"
  dtdir="/home/$name/.dotfiles"
  sudo -u "$name" git clone -b "$branch" --recurse-submodules "$1" "$dtdir" &>> "$logfile" || error "Couldn't clone $1."
  cd "$dtdir" || error "Couldn't change to dotfiles directory"

  for dir in */; do
    echo "Installing dotfiles for ${dir%/}"
    sudo -u "$name" -H stow "${dir%/}" &>> "$logfile"
  done
}


changeperms()
{
  echo "$*" > /etc/sudoers.d/wheel
  chmod 440 /etc/sudoers.d/wheel
  visudo -cf /etc/sudoers.d/wheel &>> "$logfile" || { rm /etc/sudoers.d/wheel; error "Invalid sudoers rule."; }
}

usersetup()
{
  echo "Setting up user $name"

  if ! id -u "$name" &> /dev/null; then
    error "Please create the user $name first and re-run $script_name."
  fi

  sudo usermod -aG wheel "$name"
  sudo usermod -s /bin/zsh "$name"

  mkdir -p /home/"$name"

  chown "$name":wheel /home/"$name"

  export srcdir="/home/$name/.local/src" 
  mkdir -p "$srcdir" 
  chown -R "$name":wheel "$(dirname "$srcdir")"
}

extrainstalls()
{
  cd /home/"$name" || error "Couldn't change to home directory"

  # Install vim plugins
  echo "Installing vim plugins"
  sudo -u "$name" -H nvim --headless +'PlugInstall --sync' +qa &>> "$logfile"

  # Create home folders
  for dir in bin wrk etc var tmp; do 
    sudo -u "$name" -H mkdir -p /home/"$name"/$dir
  done

  {
    systemctl start sshd.service
    systemctl enable sshd.service
    systemctl start docker.service
    systemctl enable docker.service
    systemctl start tailscaled.service
    systemctl enable tailscaled.service
  } &>> "$logfile"

  tailscale up
}

#-----------------------------------------------------------------------
#  Main installation
#-----------------------------------------------------------------------

welcome

# Check if script is run as root
[ "$EUID" -ne 0 ] && error "Please run as root."

name=${SUDO_USER:-$(whoami)}

: > "$logfile"
echo "Logging to $logfile"

usersetup || error "Failed to setup user."

refreshkeyrings

basicinstall

# Allow user to run sudo without password.
changeperms "%wheel ALL=(ALL) NOPASSWD: ALL"

echo "Installing the AUR helper..."
manualinstall "yay-bin" || error "Failed to install AUR helper."

installprograms

installdotfiles "$dotfilesrepo"

extrainstalls

echo "All done!"

printf "- Copy your private files: ~/.password-store, your GPG key, ~/.config/isyncrc, ~/.notmuch-config and ~/.config/neomutt/accounts.\n"
printf "- mbsync -a && notmuch new\n"
