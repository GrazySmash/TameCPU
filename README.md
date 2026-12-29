<p align="center"><img src="docs/icon.png" width="128" alt="TameCPU icon"></p>

# TameCPU

A menu bar app for macOS that limits how much CPU any of your running apps can use, with a Liquid Glass interface.

**TameCPU is an unofficial fork of [AppPolice](https://github.com/fuyu/AppPolice) by Maksym Stefanchuk.** It is not affiliated with or endorsed by the original author. Please report problems with this version here, not to the original project.

[По-русски](#по-русски)

<p align="center">
  <img src="docs/panel-dark.png" width="49%" alt="TameCPU panel in dark mode with two limited apps">
  <img src="docs/panel-light.png" width="49%" alt="TameCPU panel in light mode with quick limit buttons">
</p>

<details>
<summary>Preferences</summary>
<p align="center"><img src="docs/settings.png" width="60%" alt="TameCPU preferences"></p>
</details>

<sub>Screenshots use sample data.</sub>

## Features

- A limit slider for every app right in the list, from 1% to all cores
- Live CPU load, search, sorting by name, PID or CPU
- Pause all limits with one click
- Restore limits when an app is relaunched (off by default)
- English and Russian, light and dark appearance

## What changed from AppPolice

- New SwiftUI interface instead of the ChromeMenu framework and xib files
- CPU time is now measured correctly on Apple silicon. It used to be about 42 times too low, so limits had almost no effect
- Limited processes are woken up if the app crashes
- The update check was removed: its server is no longer reachable

## Requirements

A Mac with Apple silicon and macOS 26 or later.

## Install

1. Download the latest `.dmg` from [Releases](https://github.com/FerilySunlight/TameCPU/releases/latest) and open it
2. Drag TameCPU to the Applications folder
3. Open TameCPU from Applications. macOS will block the first launch, because the app is not notarized by Apple. Open System Settings → Privacy & Security and click "Open Anyway"

TameCPU has no Dock icon or window: look for its icon in the menu bar. A `.zip` with the same app is also available.

## Build

```bash
./build.sh
```

Only the Command Line Tools are needed, not Xcode. The result is `build/TameCPU.app`.

To pack it into a disk image, run `Tools/make-dmg.sh`. It needs Python 3 and an internet connection.

## How it works, and its limits

TameCPU quickly stops and resumes a process with `SIGSTOP` and `SIGCONT` so that its average load stays under the limit.

- Actual load is usually somewhat below the limit you set
- A limit applies to one process. Browsers and similar apps do much of their work in separate helper processes
- Only processes of the current user can be limited
- If TameCPU itself is force quit, a limited process may stay stopped. Resume it with `kill -CONT <PID>`
- Do not run it together with AppPolice: both would control the same processes

## По-русски

TameCPU ограничивает нагрузку на процессор для любого вашего запущенного приложения прямо из строки меню. Это **неофициальный форк [AppPolice](https://github.com/fuyu/AppPolice)** Максима Стефанчука (Maksym Stefanchuk), автор оригинала к нему отношения не имеет.

Нужен Mac на Apple silicon и macOS 26 или новее. Скачайте `.dmg` из [Releases](https://github.com/FerilySunlight/TameCPU/releases/latest), откройте его и перетащите TameCPU в «Программы». Значок появится в строке меню. Первый запуск нужно разрешить в «Системные настройки → Конфиденциальность и безопасность». Сборка: `./build.sh`, Xcode не требуется. Не запускайте одновременно с AppPolice.

## License

GNU General Public License, version 2, the same as AppPolice. See [LICENSE](LICENSE).

Copyright © 2013–2015 Maksym Stefanchuk
Copyright © 2026 Ferily (changes in TameCPU)

The icons are drawn by `Tools/make-icons.swift`.
