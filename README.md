# KVAppBase

Base project SwiftUI cho iOS 16+, Swift 6: MVVM + Clean Architecture trên 5
package nội bộ (KVRouterKit, KVDIKit, KVNetworkit, KVToastKit, KVLoggingKit).

<!-- template-only:start -->
Đây là **template**. Để tạo app mới, dùng [KVAppKit](https://github.com/khanhVu-ops/KVAppKit)
— nó kéo repo này theo version đã pin rồi đổi danh tính app.

Hai dòng marker quanh đoạn này không phải trang trí: `init-base.sh` cắt đúng khối
giữa chúng khi copy README sang repo app mới, để repo đó không tự giới thiệu mình
là template. Đừng xoá marker.
<!-- template-only:end -->

## Chạy thử

```bash
open MyApp.xcodeproj
```

Cần Xcode 16 trở lên. `MyApp/` và `MyAppTests/` là **synchronized folder**: file
thêm, xoá, di chuyển trong đó tự vào target, không phải kéo vào Xcode — và vì thế
`project.pbxproj` gần như không đổi khi thêm file, nên commit nó không sinh conflict.
Luật 13 của `check-arch.sh` canh để không ai lỡ tay "Convert to Group".

Hoặc kiểm tất cả bằng một lệnh:

```bash
./tools/verify.sh          # luật kiến trúc → localization → build → test
```

## Có gì trong này

Một vertical slice đầy đủ, đã build và test được:

- **`MyApp/Features/Order`** — list (search, pull-to-refresh, empty, error, offline) và
  detail (seed từ list hoặc fetch theo id, huỷ đơn có xác nhận).
- **`MyApp/Features/Auth`** — sign-in với validate ở use case, `DebouncedField`.
- **`DesignSystem/Modifiers`** + **`Components`** — modifier và view dùng chung:
  `onFirstAppear`, `alert(_:onDismiss:)`, `cardStyle`, `dismissKeyboardOnTap`, `tapTarget`, `readableWidth`, `adaptiveTabStyle`, `appAnimation`, `appearAnimation`,
  `LoadableContent`, `PrimaryButtonStyle`, `.pressable`. Token chuyển động `AppMotion`
  (`quick · standard · emphasized · fade`, tự về crossfade khi bật Reduce Motion).
- 19 test qua ba tầng: Domain thuần, Data qua `KVMockNetworkSession`, ViewModel
  qua `KVRouterSpy`.

## Kiến trúc

```
MyApp/            mọi source của app, một folder mang tên target
  Core/           Loadable · AlertState · AppError · AppEnvironment
  Domain/         Entities · Repository protocol · Services (port) · UseCase
  Data/           DTO · Network/{Endpoints,Interceptors} · Mapping · Local · Repositories · Testing
  DI/             mọi KVDependencyKey, và nơi duy nhất
  DesignSystem/   Foundation (token) · Components · Modifiers · Toast
  Features/       Auth/ · Order/          một folder là một luồng, không phải một màn
                  mỗi feature có <Name>Route.swift ở gốc folder của nó
  App/            entry · Navigation · Bootstrap · Session · Resources
MyAppTests/       CoreTests · DesignSystemTests · DomainTests · DataTests · FeatureTests
```

Asset nằm ở **một** catalog: `MyApp/App/Resources/Assets.xcassets` — `AppIcon`,
màu token trong `Colors/` (folder không namespace, nên `Color("BrandPrimary")` vẫn
tìm thấy), và ảnh của màn hình.

Một app target, phân tầng bằng folder. Hướng phụ thuộc chạy Core → Domain → Data
→ DI → DesignSystem → Features → App, không có mũi tên nào quay lại.

Vì tất cả nằm trong một module, **compiler không chặn** vi phạm phân tầng: file
cùng module thấy nhau không cần `import`. `tools/check-arch.sh` là thứ thay thế,
và nó suy luật từ chính source — đọc tên type khai báo dưới `Data/` rồi tìm chúng
ở nơi không được biết, nên không cần danh sách bảo trì tay.

`tools/check-arch-selftest.sh` chứng minh 17 luật đó **vẫn bắt được vi phạm**: nó
tạo một vi phạm thật cho từng luật rồi kiểm tra script có fail. Một luật im lặng
ngừng khớp còn tệ hơn không có luật.

## Bốn luật

1. `Domain` chỉ import Foundation.
2. `KVAPIClientError` không bao giờ ra khỏi `Data` — map sang `AppError` ở
   repository.
3. Feature không import `Data`.
4. View con nhận value, không nhận ViewModel. Trên iOS 16 `ObservableObject`
   invalidate theo object, nên đây là luật hiệu năng chứ không phải thẩm mỹ.

## State và navigation

Một `State` struct + một `enum Action` + `send(_:)` là cửa duy nhất để state đổi.
Alert là state, không phải effect. ViewModel đẩy **route** qua `any KVRouting`;
View đẩy **view** bằng `router.pushView { }` khi đã có object trong tay.

Chi tiết và lý do: xem skill `ios-architecture` trong KVAppKit.

## Module lớn

Feature nhỏ (Settings, About, một màn form) ở `Features/<Name>` như cũ. Feature
**lớn** — có logic riêng đáng dùng lại hay mở rộng (bản đồ, trình chỉnh sửa, đồng
bộ, render ảnh) — tách thành một folder module `MyApp/Modules/<Name>/`, vẫn trong
cùng target, không phải package:

    Modules/Map/
      MapModule.swift      cửa vào duy nhất: cấu hình + dựng ViewModel/màn
      Domain/              entity, protocol (cổng), use case, luật thuần — không SwiftUI
      Data/                adapter MapKit/CoreLocation/API — chỉ module và DI/ thấy
      UI/                  màn + ViewModel + view con của module

Khi tạo module đầu tiên, thêm dòng `Modules/` vào cây **Kiến trúc** ở trên — luật
10 so cây đó với đĩa. Luật 17 của `check-arch.sh` giữ module là một khối đóng: nó
không dùng type của app hay module khác, và `Data/` của nó chỉ chính nó và `DI/`
được nhắc. Cách tách: skill `ios-modules` trong KVAppKit.

## iPad

Template mặc định chỉ iPhone; `init-base.sh --ipad` bật universal (family 1,2, iPad
xoay 4 chiều). Code viết theo các mảnh dưới đây chạy đúng ở cả hai, nên app
chỉ-iPhone thêm iPad sau chỉ là một cờ chứ không phải viết lại màn:

- `DesignSystem/Foundation/AppLayout.swift` — `@Environment(\.appLayout)`:
  `compact · regular · wide` theo **cửa sổ**, không theo thiết bị; `columns(...)`,
  `horizontalPadding`, `gutter`; `.readableWidth()` giới hạn text/form ~680pt.
  Gốc cây gắn `.appLayoutRoot()` một lần (trong `MyApp.swift`).
- `bottomSheet` tự thành form sheet giữa màn khi cửa sổ regular.
- `.adaptiveTabStyle()` cho `TabView` gốc: iOS 18+ tab nổi trên / sidebar trên iPad.
- Màn khác hẳn nhau giữa hai cỡ: `<Name>Screen` giữ ViewModel và chọn
  `Layouts/<Name>CompactLayout` hoặc `<Name>RegularLayout` ở **một** chỗ; hai layout
  nhận value (luật 4) và dùng chung component con. ViewModel không biết size class.

Luật 15 của `check-arch.sh` chặn `UIScreen.main` và `userInterfaceIdiom` trong
`Features/`. Rule IPAD-01…08: `AGENTS.md` của KVAppKit.

## iOS 17

Đổi `ObservableObject` → `@Observable` là diff theo file, không đụng kiến trúc —
xem `ios-architecture/references/ios16.md`.

## Lệnh

```bash
./tools/check-arch.sh              # 17 luật phân tầng
./tools/check-arch-selftest.sh     # chứng minh 17 luật đó còn hiệu lực
./tools/check-l10n.sh              # text mới đã dịch đủ 19 ngôn ngữ chưa
./tools/verify.sh                  # tất cả + build + test
```

## CI/CD

Hai workflow, chạy trên self-hosted macOS runner (nhãn `varmeta`) — máy có sẵn Xcode,
simulator và **chứng chỉ ký**. Chứng chỉ không rời máy đó; GitHub chỉ trigger.

| Workflow | Khi nào | Làm gì |
|---|---|---|
| `.github/workflows/verify.yml` | push `main`, mọi PR | `./tools/verify.sh` — luật kiến trúc → self-test → localization → build → test |
| `.github/workflows/release.yml` | bấm tay (Actions → Run workflow) | `fastlane ios <lane>` |

```bash
fastlane ios build_only   # build .ipa đã ký, không upload
fastlane ios beta         # TestFlight
fastlane ios web_test     # ad-hoc → App Distribution nội bộ (var-meta)
fastlane ios release      # App Store, không tự submit review
```

Không có CocoaPods nên `build_app` nhận `project:` chứ không phải `workspace:`.

**Version:** `Info.plist` chỉ tham chiếu `$(MARKETING_VERSION)` và
`$(CURRENT_PROJECT_VERSION)`, nên hai build setting đó của target là nguồn duy nhất.

- **Marketing version** (`1.0`, `1.1`, `1.2`…) sửa tay: Xcode → target → General →
  Version, rồi commit. Mọi configuration phải cùng một số — fastlane fail nếu lệch.
- **Build number tự tăng**, không sửa tay: lane `beta`/`release` lấy build mới nhất
  trên TestFlight + 1; lane `build_only`/`web_test` dùng timestamp (`yyMMddHHmm`). Số
  được truyền qua `xcargs` lúc build, **không ghi lại vào project** — CI không đẻ ra
  commit "bump build", và số `1` trong project chỉ là giá trị cho build local.

Secret nằm ngoài repo, workflow copy vào lúc build rồi xoá (kể cả khi build đỏ):
`~/secrets/fastlane/asc-api-key.json` (dùng chung mọi app) và
`~/secrets/fastlane/signing.properties` (riêng app này, trỏ tới `.p12` + profile).
Cả hai đã nằm trong `.gitignore`. Trước lane `web_test` đầu tiên phải đặt `DIST_CODE`
trong `fastlane/Fastfile` — nó fail sớm nếu bạn quên.

## Localization

App khai **19 ngôn ngữ**: en (source) · ar · zh-Hans · zh-Hant · nl · fr · de · hi ·
id · it · ja · ko · pt-BR · pt-PT · ru · es · th · tr · vi.

Bảng dịch là **19 file `.strings`**, mỗi ngôn ngữ một thư mục:
`MyApp/App/Resources/<lang>.lproj/Localizable.strings`. Không dùng String Catalog — file phẳng
thì diff/merge đọc được, hệ dịch thuê ngoài nào cũng nhận, và Xcode không tự ghi vào nó
(catalog thì bị compiler bóc chuỗi vào rồi đóng dấu `stale` lên đúng những key đang dùng
nhiều nhất). Đánh đổi: không có cột State, và plural cần `.stringsdict` riêng.

Thêm một ngôn ngữ là ba chỗ: thư mục `.lproj`, danh sách `LANGUAGES` trong
`tools/check-l10n.sh`, và Localizations của project (Xcode → Project → Info) — synchronized
folder copy `.lproj` vào bundle nhưng không tự thêm nó vào `knownRegions`.

Luật: **text mới phải dịch đủ 19 ngôn ngữ ngay lúc thêm.** `tools/check-l10n.sh` bắt
chuỗi user-facing không đi qua catalog và chuỗi thiếu bản dịch; nợ có sẵn của template
nằm trong `tools/l10n-baseline.txt` và danh sách đó **chỉ được co lại**. Cách thêm một
string, và vì sao text xuyên tầng phải mang `LocalizedStringResource`: xem skill
`ios-l10n`.

## Project

`MyApp.xcodeproj` được commit và sửa bằng Xcode như mọi project khác — thêm package,
configuration, capability đều trong Xcode. Vài build setting có lý do không nhìn thấy
từ Xcode, ghi lại ở đây vì `project.pbxproj` không chứa được comment:

- `SWIFT_STRICT_CONCURRENCY = complete` — lỗi Sendable thành lỗi build thay vì crash
  lúc tải cao.
- `SWIFT_EMIT_LOC_STRINGS = NO` — bật thì mỗi lần build compiler bóc mọi literal trong
  `Text`/`Button` vào catalog ở trạng thái chưa dịch, làm bẩn đúng thứ `check-l10n.sh`
  vừa kiểm sạch.
- `ENABLE_TESTABILITY` chỉ `YES` ở Debug — cần cho `@testable import`, không nên ship.
- `API_BASE_URL` / `ENVIRONMENT_NAME` / `USES_STUB_BACKEND` là build setting riêng của
  target, theo từng configuration; `Info.plist` đưa chúng vào bundle.
- Ảnh từ URL đi qua Kingfisher, không dùng `AsyncImage`: nó không cache xuống đĩa,
  không downsample, và tải lại mỗi lần cell cuộn qua.
