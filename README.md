# VinylBG

Turntable fotorealistis yang berputar di desktop Mac kamu, tersinkron dengan **Apple Music** dan **Spotify**.
Aplikasi native macOS (Swift + SwiftUI + AppKit), terinspirasi oleh aplikasi *Vinyl for Mac*. Semua grafis digambar secara prosedural, tanpa aset dari aplikasi aslinya.

## Fitur

| Fitur | Keterangan |
|---|---|
| **3 scene** | **Listening Room** (ruang dengar hangat: kabinet kayu, speaker, lampu, poster album berbingkai), **After Hours** (larut malam: jendela kota, aksen neon dari warna artwork), **Turntable** (turntable besar tampak atas, minimalis) |
| **Piringan berputar** | 33⅓ RPM. Saat play piringan berakselerasi, saat pause melambat perlahan. Cover album tampil sebagai label piringan |
| **Tonearm hidup** | Lengan turun ke alur terluar saat lagu mulai, lalu bergerak ke tengah sesuai progress lagu, dan kembali ke sandaran saat berhenti |
| **Now playing** | Artwork, judul, artis, album, progress bar live, dan sisa waktu |
| **Wallpaper artwork** | Background berupa artwork yang di-blur, dengan transisi halus saat lagu berganti |
| **Di belakang ikon desktop** | Jendela berada di level desktop, click-through, dan muncul di semua Space |
| **Hide When Paused** | Sembunyikan wallpaper artwork saat musik di-pause |
| **Built-in Background on/off** | Matikan untuk memakai wallpaper kamu sendiri (hanya turntable + info yang tampil) |
| **Display Size** | Small / Medium / Large / Extra Large |
| **Position** | Kiri / tengah / kanan |
| **Music Source** | Automatic (player yang sedang memutar), Apple Music, atau Spotify |
| **Menu bar** | Tidak ada ikon Dock. Semua pengaturan dan kontrol Play/Pause/Next/Previous ada di menu bar |
| **Launch at Login** | Lewat `SMAppService` |
| **Multi-monitor** | Tampil di semua display atau hanya display utama |
| **Hemat daya** | Animasi berhenti saat layar tidur, desktop tertutup jendela fullscreen, atau piringan berhenti |
| **Privasi** | Tanpa login dan tanpa tracking. Data diambil secara lokal dari notifikasi player dan AppleScript; artwork diunduh dari server gambar Spotify/iTunes |

## Kebutuhan

- macOS 14 Sonoma atau lebih baru
- Xcode 15+ atau Command Line Tools (Swift 5.9+)
- Apple Music dan/atau Spotify (aplikasi desktop)

## Build & Jalankan

```bash
./scripts/build-app.sh
```

```bash
open build/VinylBG.app
```

Saat pertama kali jalan, macOS akan meminta izin **Automation** agar VinylBG bisa membaca Music/Spotify. Klik **OK**.
Jika tidak sengaja menolak, buka **System Settings → Privacy & Security → Automation → VinylBG** lalu aktifkan Music dan Spotify.

Untuk development cepat:

```bash
swift run
```

> Catatan: Launch at Login hanya berfungsi jika aplikasi dijalankan sebagai bundle `.app` (mis. sudah dipindah ke `/Applications`).

Build universal (arm64 + x86_64), seperti di CI:

```bash
ARCH=universal ./scripts/build-app.sh
```

## CI & Rilis

Workflow `.github/workflows/mac.yml` berjalan di `macos-latest` untuk setiap push dan pull request:

1. Memastikan versi di `VERSION` sama dengan `CFBundleShortVersionString` di `Resources/Info.plist`.
2. Membangun `VinylBG.app` universal, lalu memeriksa tanda tangan, arsitektur, dan `Info.plist`.
3. Mengunggah `VinylBG.zip` dan preview scene (`snapshots`) sebagai artifact.
4. **Rilis otomatis:** saat push ke `main` dengan versi yang belum punya tag, CI membuat tag `v<versi>` dan GitHub Release berisi `VinylBG.zip`.

Cara merilis versi baru: naikkan versi di `VERSION` **dan** `Resources/Info.plist` (keduanya harus sama), lalu merge ke `main`.

> Aplikasi hanya di-sign ad-hoc (belum dinotarisasi). Setelah mengunduh dari Release, buka lewat klik kanan → **Open** saat pertama kali, atau jalankan `xattr -dr com.apple.quarantine VinylBG.app`.

## Cara kerja

- **Deteksi lagu**: mendengarkan `DistributedNotificationCenter` (`com.apple.Music.playerInfo` dan `com.spotify.client.PlaybackStateChanged`) untuk update instan, plus polling AppleScript setiap 3 detik untuk posisi lagu yang akurat.
- **Artwork**: Apple Music lewat `raw data of artwork 1`, Spotify lewat `artwork url`. Jika keduanya gagal, cover dicari di iTunes Search API.
- **Jendela desktop**: `NSWindow` borderless di level `kCGDesktopWindowLevel + 1`, `ignoresMouseEvents = true`, `canJoinAllSpaces`.

## Struktur

```
Sources/VinylBG/
├── main.swift            # Entry point & AppDelegate
├── Settings.swift        # Pengaturan (UserDefaults)
├── NowPlaying.swift      # Integrasi Apple Music & Spotify, artwork
├── DesktopWindow.swift   # Jendela level desktop per monitor
├── TurntableView.swift   # Turntable, piringan, tonearm, fisika putaran
├── Scenes.swift          # Listening Room, After Hours, Turntable
├── NowPlayingCard.swift  # Kartu info lagu + progress bar
└── StatusMenu.swift      # Menu bar & Launch at Login
```
