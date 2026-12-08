# Flatpak groups

Add one `.txt` file per group. Use one Flathub application ID per line; blank lines and
lines beginning with `#` are ignored.

For example, `development.txt` is installed into the image and can be run with:

```sh
lyd install group development
```

The `lyd` command discovers all `.txt` files automatically. Add `gaming.txt`, for example,
and it becomes available as `lyd install group gaming` after rebuilding and installing the image.
