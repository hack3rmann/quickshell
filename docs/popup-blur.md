# Popup blur (Crystal Clear)

## The bug

`BackgroundEffect.blurRegion` must track an **unscaled** item that matches the final panel size.

If the `Region` points at a child inside `PopupReveal` (which animates `scale` / `opacity` / slide), the blur region follows the transformed pose. Result:

- Blur is smaller than the visible panel
- Edges look unblurred / “cut off”
- Especially noticeable on open and when content height changes

## The rule

For every Crystal Clear `PopupWindow` with blur + `PopupReveal`:

1. Wrap `PopupReveal` in an outer `Item` (`blurPad`) sized to `frame.implicitWidth/Height`.
2. Point `Region { item: blurPad; radius: Theme.radius }`.
3. Size the window with `implicitWidth/Height: blurPad.width/height`.
4. Keep blur as a **binding only** — never assign `BackgroundEffect.blurRegion = …` in JS (breaks after the first open). Use `blurGen++` to refresh.
5. Bump `blurGen` when `blurPad` width/height changes while blur is active.

## Skeleton

```qml
PopupWindow {
    id: root
    implicitWidth: blurPad.width
    implicitHeight: blurPad.height

    property bool blurActive: false
    property int blurGen: 0

    BackgroundEffect.blurRegion: {
        if (!root.blurActive)
            return null;
        void root.blurGen;
        return blurRegion;
    }

    Region {
        id: blurRegion
        item: blurPad
        radius: Theme.radius
    }

    Item {
        id: blurPad
        width: frame.implicitWidth
        height: frame.implicitHeight

        onWidthChanged: if (root.blurActive) root.blurGen++
        onHeightChanged: if (root.blurActive) root.blurGen++

        PopupReveal {
            id: reveal
            width: parent.width
            height: parent.height

            Rectangle {
                id: frame
                // panel chrome…
            }
        }
    }
}
```

## Applies to

| Popup | File |
|-------|------|
| WiFi | `bar/modules/NetworkPopup.qml` |
| Bluetooth | `bar/modules/BluetoothPopup.qml` |
| Power / logout | `bar/modules/PowerMenu.qml` |
| Tray context menus | `bar/modules/TrayMenu.qml` |

When adding a new blurred popup, copy this pattern — do not point `Region.item` at anything inside `PopupReveal`.

## Xray (niri)

Blur shape is requested by Quickshell (`BackgroundEffect`); **xray** is a niri compositor choice.
Crystal Clear disables wallpaper-only xray for all `quickshell-*` layers and their bar popups in `.config/niri/config.kdl` (`background-effect { xray false }`). Keep that rule when adding new namespaces.
