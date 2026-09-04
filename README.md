# multi-user-homebrew

Share a single [Homebrew](https://brew.sh) installation between multiple macOS user accounts.

> ⚠️ Homebrew is [designed for single-user use](https://docs.brew.sh/FAQ#why-does-homebrew-say-sudo-is-bad) and does not officially support multi-user configurations. This script works around that limitation, but is not endorsed by the Homebrew project. Use at your own risk.

## Requirements

- macOS with Homebrew installed (`/opt/homebrew` or `/usr/local`)
- All specified users must already exist on the system

## Usage

```bash
curl -fsSL https://raw.githubusercontent.com/bradennss/multi-user-homebrew/main/setup.sh | sudo bash -s user1 user2 [user3 ...]
```

The script is idempotent and safe to run any number of times.

## What it does

1. Creates a `brewers` group (if it doesn't exist)
2. Adds each user to the group
3. Sets group ownership and write permissions on the Homebrew prefix
4. Sets the setgid bit so new files inherit the group automatically
5. Applies an inheritable ACL so new files stay group-writable
6. Configures `git safe.directory` for each user (required for `brew update`)
7. Adds `brew shellenv` to each user's shell config (`.zshrc`, `.bash_profile`, or `.profile`)

## Verify

After running, log in as each user and run:

```bash
brew doctor
```

## Maintenance

This is a one-time setup. The inheritable ACL keeps new files group-writable
on its own, so you should not need to re-run the script to fix permissions.

One case still needs a re-run: files _moved_ into the prefix from elsewhere do
not inherit the ACL (macOS only applies inheritance to newly created files).
After a migration or restore, run the script again to repair the tree.

## License

MIT
