#!/usr/bin/env bash
#
# A test for the tests: proves each rule in check-arch.sh actually fails when
# violated.
#
# A layering check that quietly stops matching is worse than no check, because
# the green tick then certifies the opposite of what it claims. This introduces
# one real violation per rule, asserts the check fails, and restores the file.
#
# Run it whenever check-arch.sh changes. It is cheap — a few seconds.

set -uo pipefail
cd "$(dirname "$0")/.."
check_arch="$PWD/tools/check-arch.sh"

# Tầng nằm trong folder mang tên target (= tên `.xcodeproj`) — xem check-arch.sh.
app="$(basename "$(ls -d ./*.xcodeproj 2>/dev/null | head -1)" .xcodeproj)"
cd "$app" || exit 1

pass_count=0 fail_count=0
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

skip_count=0

# Probe dựng file của chính nó rồi xoá đi, không sửa file có sẵn.
#
# Bản đầu append vào `Domain/Entities/Order.swift`, `Features/Order/…` — tức là
# vào demo. Điều đó chỉ đúng trong template: một app tạo bằng `init-base` không
# có demo, và cả tám probe đầu tiên báo đỏ vì `No such file or directory` —
# self-test đỏ trong một repo hoàn toàn sạch. Probe phải tự mang theo vi phạm
# của nó thì mới chạy được ở mọi repo dùng bộ luật này.
#
# probe_file <rule name> <path> <nội dung file>
probe_file() {
    local name="$1" file="$2" body="$3"
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$body" > "$file"
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m %s — vi phạm KHÔNG bị bắt\n' "$name"
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m %s\n' "$name"
        pass_count=$((pass_count + 1))
    fi
    rm -f "$file"
}

# Vài luật suy tên type từ chính source (2, 3): không có tầng Data thì không có
# gì để vi phạm, và một probe luôn xanh ở đó là một lời chứng nhận rỗng. Bỏ qua
# **có nêu lý do** — cùng bài học của doctor.sh: một phép kiểm báo xanh (hay đỏ)
# cho trạng thái không liên quan sẽ dạy người ta bỏ qua màu của nó.
skip() {
    printf '\033[33m–\033[0m %s — bỏ qua: %s\n' "$1" "$2"
    skip_count=$((skip_count + 1))
}

echo "Kiểm tra check-arch.sh có thật sự bắt được vi phạm:"
echo

# Baseline: phải sạch trước khi thử, nếu không kết quả vô nghĩa.
if ! "$check_arch" >/dev/null 2>&1; then
    echo "Repo đang có vi phạm sẵn — sửa trước rồi chạy lại self-test."
    exit 1
fi

probe_file "1 · Domain import framework" \
    Domain/__Probe.swift "import SwiftUI"

# Luật 2 và 3 đọc tên type khai trong Data/ rồi tìm chúng ở nơi không được biết.
# Nên probe phải dựng cả hai đầu: một type trong Data, và một chỗ dùng nó.
if [ -d Data ]; then
    printf 'struct ZZProbeDTO { let id: String }\n' > Data/ZZProbeDTO.swift

    probe_file "2 · Domain dùng type của Data" \
        Domain/__Probe.swift "func __probe() { _ = ZZProbeDTO.self }"

    probe_file "3 · Feature dùng type của Data" \
        Features/__Probe.swift "func __probe() { _ = ZZProbeDTO.self }"

    rm -f Data/ZZProbeDTO.swift
else
    skip "2 · Domain dùng type của Data" "app không có tầng Data"
    skip "3 · Feature dùng type của Data" "app không có tầng Data"
fi

# Probe phải là code thật, không phải comment — luật 4 cố tình bỏ qua comment.
probe_file "4 · ViewModel gọi pushView" \
    Features/__ProbeViewModel.swift "func __probe() { router.pushView { } }"

probe_file "5 · Transport type lọt ra Feature" \
    Features/__Probe.swift "func __probe() -> KVAPIClientError? { nil }"

probe_file "6 · Color literal trong Feature" \
    Features/__Probe.swift "let __probe = Color(red: 1, green: 0, blue: 0)"

# `#Preview` trong chính probe là có chủ đích: thiếu nó thì luật 11 cũng đỏ, và
# probe này sẽ xanh vì lý do của luật khác — đúng kiểu chứng nhận rỗng mà cả file
# này sinh ra để chặn.
probe_file "7 · View con giữ ViewModel" Features/__Probe.swift \
"import SwiftUI
struct __Probe: View { let viewModel: ZZProbeViewModel; var body: some View { EmptyView() } }
#Preview { EmptyView() }"

probe_file "8 · Dependency key ngoài DI/" Features/__Probe.swift \
    "enum __ProbeKey: KVDependencyKey { static let liveValue = 0 }"

# Luật 9 và 10 không kiểm được bằng cách thêm một dòng vào file Swift: một cái là
# folder, hai cái còn lại là câu README nói về chính cây source và chính script này.
probe_dir() {
    mkdir -p Domain/__probe
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 9 · Folder rỗng — vi phạm KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 9 · Folder rỗng\n'
        pass_count=$((pass_count + 1))
    fi
    rmdir Domain/__probe
}
probe_dir

probe_readme() {
    cp ../README.md "$tmp/readme"
    mkdir -p __ProbeLayer && touch __ProbeLayer/keep.swift
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 10 · README lệch đĩa (tầng trong folder source) — vi phạm KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 10 · README lệch đĩa (tầng trong folder source)\n'
        pass_count=$((pass_count + 1))
    fi
    rm -rf __ProbeLayer
    cp "$tmp/readme" ../README.md
}
probe_readme

# Nửa kia của luật 10: folder ở gốc repo, cạnh folder source.
probe_readme_root() {
    mkdir -p ../ZZProbeRoot && touch ../ZZProbeRoot/keep.swift
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 10c · README lệch đĩa (gốc repo) — vi phạm KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 10c · README lệch đĩa (gốc repo)\n'
        pass_count=$((pass_count + 1))
    fi
    rm -rf ../ZZProbeRoot
}
probe_readme_root

probe_readme_count() {
    cp ../README.md "$tmp/readme"
    perl -pi -e 's/\b\d+ luật/999 luật/' ../README.md
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 10b · README nói sai số luật — KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 10b · README nói sai số luật\n'
        pass_count=$((pass_count + 1))
    fi
    cp "$tmp/readme" ../README.md
}
probe_readme_count

# Luật 11 cũng không kiểm được bằng cách thêm một dòng: phải có một View KHÔNG preview.
probe_preview() {
    cat > DesignSystem/Components/__ProbeView.swift <<'SWIFT'
import SwiftUI
struct __ProbeView: View { var body: some View { EmptyView() } }
SWIFT
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 11 · View thiếu #Preview — vi phạm KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 11 · View thiếu #Preview\n'
        pass_count=$((pass_count + 1))
    fi
    rm -f DesignSystem/Components/__ProbeView.swift
}
probe_preview

# Luật 12: hai nửa, hai probe. Một luật hai nửa mà chỉ probe một nửa thì nửa kia
# được chứng nhận miễn phí — đúng bài học của luật 10.
probe_sheet_overlay() {
    cat > DesignSystem/Components/__ProbeOverlaySheet.swift <<'SWIFT'
import SwiftUI
struct __ProbeContentSheet: View { var body: some View { EmptyView() } }
struct __ProbeOverlayHost: View {
    var body: some View {
        Color.clear.overlay { __ProbeContentSheet() }
    }
}
#Preview { __ProbeOverlayHost() }
SWIFT
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 12a · Sheet dựng trong .overlay — KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 12a · Sheet dựng trong .overlay\n'
        pass_count=$((pass_count + 1))
    fi
    rm -f DesignSystem/Components/__ProbeOverlaySheet.swift
}
probe_sheet_overlay

# Nửa thứ hai: `.sheet` dựng một View mà không đặt nền presentation.
probe_sheet() {
    cat > DesignSystem/Components/__ProbeSheetHost.swift <<'SWIFT'
import SwiftUI
struct __ProbeSheet: View { var body: some View { EmptyView() } }
struct __ProbeSheetHost: View {
    @State private var shown = false
    var body: some View {
        Color.clear.sheet(isPresented: $shown) { __ProbeSheet() }
    }
}
#Preview { EmptyView() }
SWIFT
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 12b · Sheet thiếu nền presentation — vi phạm KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 12b · Sheet thiếu nền presentation\n'
        pass_count=$((pass_count + 1))
    fi
    rm -f DesignSystem/Components/__ProbeSheetHost.swift
}
probe_sheet

# Luật 13: đổi folder source về group thường ngay trong pbxproj, rồi trả lại.
probe_synced() {
    local pbx
    pbx="$(ls -d ../*.xcodeproj | head -1)/project.pbxproj"
    cp "$pbx" "$tmp/pbxproj"
    awk -v d="/* $app */ = {" 'index($0, d) { print; getline; sub(/PBXFileSystemSynchronizedRootGroup/, "PBXGroup") } { print }' \
        "$tmp/pbxproj" > "$pbx"
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m 13 · Folder source thành group thường — KHÔNG bị bắt\n'
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m 13 · Folder source thành group thường\n'
        pass_count=$((pass_count + 1))
    fi
    cp "$tmp/pbxproj" "$pbx"
}
probe_synced

probe_file "14 · Ẩn nút back làm mất swipe" Features/__Probe.swift \
    'import SwiftUI
struct ZZProbeView: View { var body: some View { Text(verbatim: "x").navigationBarBackButtonHidden(true) } }'

probe_file "14 · Tắt back swipe cả stack" App/__Probe.swift \
    'let __probe = KVRouterHost(router: router, interactivePopEnabled: false) { EmptyView() }'

probe_file "15 · Feature đọc UIScreen.main.bounds" Features/__Probe.swift \
    'import SwiftUI
let __probeWidth = UIScreen.main.bounds.width'

probe_file "15 · Feature rẽ bố cục theo userInterfaceIdiom" Features/__Probe.swift \
    'import UIKit
let __probeIsPad = UIDevice.current.userInterfaceIdiom == .pad'

probe_file "16 · Spring viết số tay trong Feature" Features/__Probe.swift \
    'import SwiftUI
func __probe() { withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {} }'

probe_file "16 · .animation(.easeInOut) trong Feature" Features/__Probe.swift \
    'import SwiftUI
struct ZZProbeView: View { var body: some View { Text(verbatim: "x").animation(.easeInOut(duration: 0.2), value: 1) } }'

# Luật 17: dựng một module thật (Domain + Data + cửa), vi phạm từng chiều, rồi xoá
# **đúng** module thử. `Modules/` chỉ bị xoá khi chính selftest tạo ra nó (template
# chưa có module, để lại là luật 9 và 10 đỏ). App đã có module thật thì
# `rm -rf Modules` là xoá code của người ta — đã xảy ra thật ở app đầu tiên dùng
# module: cả module chưa commit bị xoá sạch trong một lần `verify.sh`.
probe_module() {
    local name="$1" file="$2" body="$3"
    mkdir -p Modules/ZZProbe/Domain Modules/ZZProbe/Data
    printf '%s\n' 'public protocol ZZProbeSearching: Sendable {}' > Modules/ZZProbe/Domain/ZZProbeSearching.swift
    printf '%s\n' 'struct ZZProbeClient: ZZProbeSearching {}' > Modules/ZZProbe/Data/ZZProbeClient.swift
    mkdir -p Modules/ZZProbe/UI
    printf '%s\n' 'struct ZZProbeScreen {}' > Modules/ZZProbe/UI/ZZProbeScreen.swift
    printf '%s\n' 'enum ZZProbeModule { static func make() -> any ZZProbeSearching { ZZProbeClient() } }' \
        > Modules/ZZProbe/ZZProbeModule.swift
    mkdir -p "$(dirname "$file")"
    printf '%s\n' "$body" > "$file"
    if "$check_arch" >/dev/null 2>&1; then
        printf '\033[31m✗\033[0m %s — vi phạm KHÔNG bị bắt\n' "$name"
        fail_count=$((fail_count + 1))
    else
        printf '\033[32m✓\033[0m %s\n' "$name"
        pass_count=$((pass_count + 1))
    fi
    rm -f "$file"
    rm -rf Modules/ZZProbe
    rmdir Modules 2>/dev/null || true   # chỉ xoá khi rỗng, tức là selftest đã tạo nó
}

probe_module "17a · Module dùng type của app" Modules/ZZProbe/Domain/ZZProbeLeak.swift \
    'let __probe = AppNavigation.self'

probe_module "17b · Ngoài module gọi thẳng Data của module" App/__Probe.swift \
    'let __probe = ZZProbeClient()'

probe_module "17d · Feature dựng thẳng màn trong UI/ của module" App/__Probe.swift \
    'let __probe = ZZProbeScreen()'

probe_module "17c · Domain của module dùng Data của nó" Modules/ZZProbe/Domain/ZZProbeLeak.swift \
    'let __probe = ZZProbeClient()'

echo
if [ "$fail_count" -gt 0 ]; then
    printf '\033[31m%d/%d phép kiểm không bắt được vi phạm.\033[0m\n' "$fail_count" "$((pass_count + fail_count))"
    exit 1
fi
printf '\033[32mCả %d phép kiểm đều bắt được vi phạm.\033[0m\n' "$pass_count"
[ "$skip_count" -gt 0 ] && printf '\033[33m%d phép kiểm bỏ qua vì app không có tầng tương ứng.\033[0m\n' "$skip_count"
exit 0
