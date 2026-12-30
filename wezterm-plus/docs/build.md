# Build guide

## Requirements

Windows builder:

- Windows 10/11 x64
- Python 3
- .NET Framework 4.x `csc.exe` (present on typical Windows installs)
- Inno Setup 6/7 for the setup EXE
- Network access unless `--offline` / `-Offline` is used with a populated `cache/downloads`

macOS builder (on hold):

- Matching `arm64` or `x86_64` host
- Python 3, Xcode command line tools or equivalent compiler toolchain for Git
- `hdiutil`

## Shared resolver

```text
python scripts/resolve-dependencies.py --os windows --arch x86_64
python scripts/resolve-dependencies.py --os macos --arch arm64
```

The resolver reads `dependencies.lock.json`, downloads HTTPS artifacts, and aborts on hash mismatch. It never rewrites the lock file.

## Outputs

Windows:

- `dist/WezTermPlus-vX.Y.Z-windows-x64-setup.exe`
- `dist/WezTermPlus-vX.Y.Z-windows-x64-portable.zip`

Git and Clink are not packaged. The build still fetches and verifies them, embeds their pins, and unpacks them into `build/windows/deps` for the tests.

macOS:

- `dist/WezTermPlus-vX.Y.Z-macos-arm64.dmg`
- `dist/WezTermPlus-vX.Y.Z-macos-x64.dmg`

## Failure behavior

Non-zero exit codes:

- 2 lock/hash error
- 3 download error
- 4 architecture error
- 5 extract error
- 6 verification error
