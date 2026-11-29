# KVAppBase — Claude Code

Đây là **template**, không phải một app. Mọi thứ sửa ở đây sẽ được nhân ra mọi
project tạo sau đó, nên một chỗ sai ở đây đắt hơn một chỗ sai trong app thật.

Rule đầy đủ và toàn bộ skill nằm ở **KVAppKit**, không ở đây (`AGENTS.md` +
`.claude/skills/` của kit). App tạo từ template mang kit đi theo; bản thân template
thì không. Kit thường được clone cạnh repo này — `../KVAppKit` — nên khi làm việc
trong repo này, đọc file tương ứng trong kit trước khi viết Swift:

| Việc | Đọc |
|---|---|
| Tạo/sửa bất kỳ file Swift nào | `../KVAppKit/.claude/skills/ios-architecture/` |
| Chạm bất kỳ symbol `KV*` | `../KVAppKit/.claude/skills/kv-packages/` |
| Nói là đã xong | `../KVAppKit/.claude/skills/ios-verify/` |

Không thấy kit ở đó thì hỏi đường dẫn, đừng đoán luật từ trí nhớ.

## Bốn luật

1. `Domain` chỉ import Foundation.
2. `KVAPIClientError` không ra khỏi `Data` — map sang `AppError` ở repository.
3. Feature không import `Data`.
4. View con nhận value, không nhận ViewModel (luật hiệu năng iOS 16).

## iPad

Màn mới đọc `@Environment(\.appLayout)` / `horizontalSizeClass`, không bao giờ
`UIScreen.main` hay `userInterfaceIdiom` trong `Features/` (luật 15). Sheet dùng
`bottomSheet` (tự thành form sheet trên iPad). Chi tiết: README mục iPad, rule
IPAD-* trong `../KVAppKit/AGENTS.md`.

## Module lớn

Feature lớn có logic riêng (map, editor, sync…) → `MyApp/Modules/<Name>/{Domain,Data,UI}`
+ `<Name>Module.swift` làm cửa. Feature nhỏ ở lại `Features/`. Luật 17 canh ranh
giới. Skill `ios-modules` trong kit.

## Chuyển động

Animation trong `Features/` dùng `AppMotion` qua `withAppAnimation` / `.appAnimation`
(luật 16), không viết số spring/ease. Animation là việc của View, không của
ViewModel. Chi tiết: skill `ui-motion` trong kit.

## Text

App khai 19 ngôn ngữ. **Mọi text mới phải vào cả 19 file `MyApp/App/Resources/<lang>.lproj/Localizable.strings`,
với bản dịch thật, ngay lúc thêm** — `tools/check-l10n.sh` fail nếu thiếu. Nợ cũ của
template nằm trong `tools/l10n-baseline.txt`, và file đó chỉ được co lại. Chi tiết:
skill `ios-l10n` trong kit.

## Trước khi nói xong

```bash
./tools/verify.sh
```

17 luật → self-test → l10n → build + test.

Sửa `check-arch.sh` thì chạy `check-arch-selftest.sh`. Một luật im lặng ngừng
khớp còn tệ hơn không có luật, vì dấu tick xanh lúc đó chứng nhận điều ngược lại.

## Project — không có XcodeGen

`MyApp.xcodeproj` được commit và là nguồn thật. `MyApp/` và `MyAppTests/` là
**synchronized folder** (Xcode 16+): file mới/xoá/di chuyển trong đó tự vào target,
không cần làm gì với project. Luật 13 fail nếu chúng bị đổi về group thường.

Sửa `project.pbxproj` bằng tay chỉ khi không có cách nào khác — và luôn
`plutil -lint` sau đó. Package, configuration, capability: thêm trong Xcode.

Version: `MARKETING_VERSION` (1.0, 1.1…) ở build settings **của target**, sửa tay rồi
commit. Build number fastlane tự tăng lúc build, không ghi lại vào project.

## Cây folder

Mọi source nằm trong `MyApp/` (trùng tên `.xcodeproj` và target), test trong
`MyAppTests/`; `init-base.sh` đổi cả ba sang tên module. Script trong `tools/` đọc
tên folder từ tên `.xcodeproj`, nên đừng viết cứng `MyApp/` vào đó.

Asset có **một** catalog: `MyApp/App/Resources/Assets.xcassets` — màu token nằm
trong `Colors/`. Đừng tạo catalog thứ hai.

## Riêng cho template

- README.md có khối `<!-- template-only -->`; `init-base.sh` của kit cắt đúng khối
  đó khi copy sang repo app. Giữ marker.
- Đổi tên hoặc thêm folder tầng (trong `MyApp/` hay ở root) thì phải cập nhật README (luật 10 kiểm),
  và cân nhắc rule/skill nào trong kit đang mô tả cây này.
- `USES_STUB_BACKEND: YES` chỉ đúng cho Debug của template, để nó chạy được ngay
  khi chưa có backend.
- `API_BASE_URL` / `USES_STUB_BACKEND` chỉ được đọc ở `Data/Network/AppEnvironment+API.swift`.
  App tool (init-base không cờ) xoá `Data/` rồi gỡ hai key khỏi build settings và
  `Info.plist` — đọc chúng ở chỗ khác là app tool assert lúc launch.
