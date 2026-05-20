# PasteMVP

PasteMVP is a native macOS 14+ SwiftUI clipboard history MVP inspired by Paste.

## Features

- Menu bar resident app with no Dock window.
- Global `Command + Shift + V` shortcut.
- Bottom floating clipboard history panel.
- Persistent text and image clipboard history.
- Text search, keyboard selection, item deletion, and clear-all.
- Selecting an item writes it back to the system clipboard without auto-pasting.

## Requirements

- macOS 14 or newer.
- Full Xcode installation for building and running the app.

## Build

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer \
  xcodebuild -project PasteMVP.xcodeproj \
  -scheme PasteMVP \
  -configuration Debug \
  -derivedDataPath .build/DerivedData \
  build
```

The debug app is written to:

```txt
.build/DerivedData/Build/Products/Debug/PasteMVP.app
```
