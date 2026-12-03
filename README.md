# quickshell-config

Quickshell launcher for Niri (fuzzy app search + math).


## Tray icons

Install the Rust converter with its bundled weights.

```sh
cargo install --locked --git ssh://git@github.com/hack3rmann/qs-simbolic.git --bin qs-symbolic
qs-symbolic icon.png -o icon.svg
```

The tray uses an exact symbolic theme icon when available and converts other icons locally. The helper must be on Quickshell's PATH. [Training results and reproduction](https://github.com/hack3rmann/qs-simbolic#training-run)
