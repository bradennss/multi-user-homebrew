#!/bin/bash
set -euo pipefail

GROUP_NAME="brewers"
GROUP_GID=""
BREW_PREFIX=""
USERS=()

usage() {
  echo "Usage: sudo $0 <user1> <user2> [user3 ...]"
  echo ""
  echo "Sets up a shared Homebrew installation for multiple macOS users."
  echo "Safe to run multiple times (idempotent)."
  exit 1
}

if [[ $EUID -ne 0 ]]; then
  echo "Error: This script must be run with sudo."
  exit 1
fi

if [[ $# -lt 2 ]]; then
  usage
fi

USERS=("$@")

# Detect Homebrew prefix
if [[ -d /opt/homebrew ]]; then
  BREW_PREFIX="/opt/homebrew"
elif [[ -d /usr/local/Homebrew ]]; then
  BREW_PREFIX="/usr/local"
else
  echo "Error: Homebrew installation not found."
  exit 1
fi

echo "Homebrew prefix: $BREW_PREFIX"

# Validate that all users exist
for user in "${USERS[@]}"; do
  if ! dscl . -read /Users/"$user" &>/dev/null; then
    echo "Error: User '$user' does not exist."
    exit 1
  fi
done

# Create the brewers group if it doesn't exist
if dscl . -read /Groups/"$GROUP_NAME" &>/dev/null; then
  echo "Group '$GROUP_NAME' already exists."
  GROUP_GID=$(dscl . -read /Groups/"$GROUP_NAME" PrimaryGroupID | awk '{print $2}')
else
  # Find next available GID starting at 500
  GROUP_GID=500
  while dscl . -search /Groups PrimaryGroupID "$GROUP_GID" &>/dev/null; do
    GROUP_GID=$((GROUP_GID + 1))
  done
  echo "Creating group '$GROUP_NAME' with GID $GROUP_GID..."
  dscl . -create /Groups/"$GROUP_NAME"
  dscl . -create /Groups/"$GROUP_NAME" PrimaryGroupID "$GROUP_GID"
fi

# Add users to the group
for user in "${USERS[@]}"; do
  if dscl . -read /Groups/"$GROUP_NAME" GroupMembership 2>/dev/null | grep -qw "$user"; then
    echo "User '$user' is already in group '$GROUP_NAME'."
  else
    echo "Adding '$user' to group '$GROUP_NAME'..."
    dscl . -append /Groups/"$GROUP_NAME" GroupMembership "$user"
  fi
done

# Set group ownership
echo "Setting group ownership to '$GROUP_NAME' on $BREW_PREFIX..."
chgrp -R "$GROUP_NAME" "$BREW_PREFIX"

# Set group-write permissions
echo "Setting group-write permissions..."
chmod -R g+w "$BREW_PREFIX"

# Set setgid bit on directories
echo "Setting setgid bit on directories..."
find "$BREW_PREFIX" -type d -exec chmod g+s {} +

# Apply an inheritable ACL so the group keeps write access on files created later
ACL_ENTRY="group:$GROUP_NAME allow list,add_file,search,add_subdirectory,delete_child,delete,readattr,writeattr,readextattr,writeextattr,readsecurity,file_inherit,directory_inherit"
echo "Applying ACL for group '$GROUP_NAME'..."
find "$BREW_PREFIX" ! -type l -exec chmod +a "$ACL_ENTRY" {} +

# Configure git safe.directory for each user
for user in "${USERS[@]}"; do
  home_dir=$(dscl . -read /Users/"$user" NFSHomeDirectory | awk '{print $2}')
  gitconfig="$home_dir/.gitconfig"

  if [[ -f "$gitconfig" ]] && grep -q "$BREW_PREFIX" "$gitconfig" 2>/dev/null; then
    echo "git safe.directory already set for '$user'."
  else
    echo "Setting git safe.directory for '$user'..."
    su - "$user" -c "git config --global --add safe.directory $BREW_PREFIX"
  fi
done

# Add brew shellenv to each user's shell config
SHELLENV_LINE="eval \"\$($BREW_PREFIX/bin/brew shellenv)\""

for user in "${USERS[@]}"; do
  home_dir=$(dscl . -read /Users/"$user" NFSHomeDirectory | awk '{print $2}')
  shell=$(dscl . -read /Users/"$user" UserShell | awk '{print $2}')

  case "$shell" in
    */zsh)  rc_file="$home_dir/.zshrc" ;;
    */bash) rc_file="$home_dir/.bash_profile" ;;
    *)      rc_file="$home_dir/.profile" ;;
  esac

  if [[ -f "$rc_file" ]] && grep -qF "brew shellenv" "$rc_file" 2>/dev/null; then
    echo "brew shellenv already in $rc_file for '$user'."
  else
    echo "Adding brew shellenv to $rc_file for '$user'..."
    echo "$SHELLENV_LINE" >> "$rc_file"
    chown "$user" "$rc_file"
  fi
done

echo ""
echo "Done. All users can now share Homebrew."
echo "Each user should open a new terminal and run 'brew doctor' to verify."
