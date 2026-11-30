#!/usr/bin/env bash
#
# Enforces the layering rules on a single-target app.
#
# Why this file carries more weight here than in a multi-module setup: files in
# the same Swift module see each other with no `import` line at all. So
# "Features must not touch Data" cannot be checked by grepping imports — there is
# nothing to grep. Instead this script reads the *type names declared in each
# folder* and then looks for those names being used from folders that should not
# know them. That derives the rule from the source itself, so it keeps working as
# the code grows and never needs a hand-maintained list.
#
# Framework imports (SwiftUI, KVNetworkit, …) are still real imports, so those
# rules stay simple.
#
# Usage:  ./tools/check-arch.sh        Exit 0 = clean, 1 = at least one violation.

set -uo pipefail
cd "$(dirname "$0")/.."
self="$PWD/tools/$(basename "$0")"

# Mọi tầng nằm trong một folder mang tên target — trùng tên `.xcodeproj` — như
# một project Xcode bình thường. Đọc tên từ đó chứ không viết cứng `MyApp`: sau
# init-base folder này là `<Module>/`, và một script tìm `MyApp/` sẽ không thấy
# gì để kiểm rồi báo xanh cả loạt.
project="$(ls -d ./*.xcodeproj 2>/dev/null | head -1)"
app="$(basename "$project" .xcodeproj)"
[ -n "$app" ] && [ -d "$app" ] || {
    printf '\033[31m✗\033[0m không thấy folder source "%s" (theo tên .xcodeproj)\n' "$app"
    exit 1
}
pbxproj="$PWD/$project/project.pbxproj"
cd "$app"

failures=0

# grep, nhưng bỏ những dòng khớp mà nội dung bắt đầu bằng comment.
# Doc comment nhắc tên type là chuyện bình thường và đáng khuyến khích —
# `/// `OrderDTO` in Data is what the backend sends` không phải vi phạm.
code_grep() {
    grep -rnE "$@" 2>/dev/null | grep -vE ':[0-9]+:[[:space:]]*(///?|\*|/\*)' || true
}

fail() { printf '\033[31m✗\033[0m %s\n' "$1"; shift; printf '    %s\n' "$@"; failures=$((failures + 1)); }
pass() { printf '\033[32m✓\033[0m %s\n' "$1"; }

# Top-level type names declared under a folder.
declared_types() {
    code_grep '^(final |public |internal )*(struct|class|enum|protocol|actor) [A-Z][A-Za-z0-9_]*' \
        --include="*.swift" "$1" \
        | grep -oE '(struct|class|enum|protocol|actor) [A-Z][A-Za-z0-9_]*' \
        | awk '{print $NF}' | sort -u
}

# Uses of any name in $2 (newline-separated) from the folders in $3...
uses_of() {
    local names="$1"; shift
    [ -n "$names" ] || return 0
    local pattern
    pattern="\\b($(echo "$names" | paste -sd'|' -))\\b"
    code_grep "$pattern" --include="*.swift" "$@"
}

# Module lớn (Map, Editor…) sống ở `Modules/<Name>/{Domain,Data,UI}` — xem luật 17.
# Hai biến dưới đây để các luật khác soi luôn phần tương ứng trong module; không có
# module nào thì chúng rỗng và các luật chạy y như trước.
module_domains=$(ls -d Modules/*/Domain 2>/dev/null | tr '\n' ' ')
module_presentation=$(ls -d Modules/*/Domain Modules/*/UI 2>/dev/null | tr '\n' ' ')

# ---------------------------------------------------------------------------
# 1. Domain and Core stay free of delivery frameworks.
#    These are real imports, so this is a plain check. The moment Domain imports
#    SwiftUI or a networking package, business rules stop being testable in
#    milliseconds and start needing a simulator.
# ---------------------------------------------------------------------------
hits=$(code_grep '^import (SwiftUI|UIKit|KVNetworkit|KVRouterKit|KVRouterCore|KVDIKit|KVToastKit|KVLoggingKit)' \
    --include="*.swift" Core Domain $module_domains)
if [ -n "$hits" ]; then
    fail "Core/Domain imports a delivery framework" "$hits"
else
    pass "Core and Domain import nothing but Foundation"
fi

# ---------------------------------------------------------------------------
# 2. Domain does not know Data exists.
#    Derived from the source: every type declared under Data/ must be absent from
#    Domain/ and Core/. This is the dependency inversion the whole layering rests
#    on — Data implements Domain's protocols, never the other way round.
# ---------------------------------------------------------------------------
data_types=$(declared_types Data)
hits=$(uses_of "$data_types" Core Domain)
if [ -n "$hits" ]; then
    fail "Domain/Core references a type declared in Data" "$hits"
else
    pass "Domain does not know Data exists ($(echo "$data_types" | wc -l | tr -d ' ') types checked)"
fi

# ---------------------------------------------------------------------------
# 3. Features never touch Data.
#    A feature that reaches for a concrete repository has skipped the protocol
#    that makes it testable, and coupled a screen to a wire format.
#
#    Data/Testing is exempt as a *source* of names: stubs exist to be injected
#    into tests, and DI names them for `testValue`.
# ---------------------------------------------------------------------------
data_types_no_stubs=$(declared_types Data | grep -vE '^(Stub|InMemory)' || true)
hits=$(uses_of "$data_types_no_stubs" Features)
if [ -n "$hits" ]; then
    fail "A feature references a type declared in Data" "$hits"
else
    pass "No feature touches Data"
fi

# ---------------------------------------------------------------------------
# 4. ViewModels do not reach into the view layer.
#    `pushView` needs KVViewRouting, which only KVRouterKit exposes. A ViewModel
#    that builds a view cannot be tested against KVRouterSpy, and has moved a
#    presentation decision into the model layer.
# ---------------------------------------------------------------------------
hits=""
while IFS= read -r file; do
    [ -n "$file" ] || continue
    # Strip trailing comments first. A line like
    #   import KVRouterCore   // no SwiftUI here, so `pushView` is unreachable
    # is prose about the rule, not a violation of it — and the first version of
    # this check flagged exactly that, in this repo's own source.
    code="$(sed 's|//.*||' "$file")"
    grep -qE '^import (KVRouterKit|SwiftUI)[[:space:]]*$' <<<"$code" \
        && hits="$hits$file: imports KVRouterKit/SwiftUI (use KVRouterCore)"$'\n'
    # `\bpushView\b`, not `pushView\(`: the common spelling is a trailing
    # closure — `router.pushView { DetailView() }` — which has no paren at all.
    # The paren-only pattern silently passed that, which the self-test caught.
    grep -qE '\bpushView\b' <<<"$code" \
        && hits="$hits$file: calls pushView (that belongs in the View)"$'\n'
done < <(find Core Domain Data DI Features Modules App -name "*ViewModel.swift" 2>/dev/null)
if [ -n "$hits" ]; then
    fail "ViewModel reaches into the view layer" "$hits"
else
    pass "ViewModels stay on KVRouterCore"
fi

# ---------------------------------------------------------------------------
# 5. Transport errors do not escape Data.
#    They are mapped to AppError at the repository boundary. A ViewModel
#    switching on a status code breaks the day the transport changes.
# ---------------------------------------------------------------------------
hits=$(code_grep '\bKVAPIClientError\b|\bKVAPIEndpointProtocol\b|\bJSONDecoder\b' \
    --include="*.swift" Core Domain Features $module_presentation)
if [ -n "$hits" ]; then
    fail "A transport type leaked out of Data" "$hits"
else
    pass "Only AppError crosses layer boundaries"
fi

# ---------------------------------------------------------------------------
# 6. No colour literals outside DesignSystem.
#    A hard-coded colour cannot be restyled, has no dark variant, and is
#    invisible to whoever regenerates tokens from Figma.
# ---------------------------------------------------------------------------
hits=$(code_grep 'Color\((red:|hex:)|#colorLiteral' --include="*.swift" Features Modules App Domain Data)
if [ -n "$hits" ]; then
    fail "Colour literal outside DesignSystem" "$hits"
else
    pass "All colours come from DesignSystem"
fi

# ---------------------------------------------------------------------------
# 7. Child views take values, not the ViewModel.
#    On iOS 16 `ObservableObject` invalidates per object, so a child holding the
#    ViewModel re-renders on every unrelated change. Handing it a value lets
#    SwiftUI skip the subtree — this is the whole iOS 16 performance strategy.
#    A screen owning its ViewModel with @StateObject is the allowed case.
# ---------------------------------------------------------------------------
hits=""
while IFS= read -r file; do
    [ -n "$file" ] || continue
    case "$(basename "$file")" in *ViewModel.swift) continue ;; esac
    found=$(grep -nE '(let|var) +[a-zA-Z]+ *: *[A-Z][A-Za-z]*ViewModel' "$file" \
        | grep -v '@StateObject' || true)
    [ -n "$found" ] && hits="$hits$file:"$'\n'"$found"$'\n'
done < <(find Features Modules App DesignSystem -name "*.swift" 2>/dev/null)
if [ -n "$hits" ]; then
    fail "A child view holds a ViewModel instead of values" "$hits"
else
    pass "Child views take values, not ViewModels"
fi

# ---------------------------------------------------------------------------
# 8. Dependency keys live in DI only.
#    Features read keys; only the composition root writes them. A key declared
#    inside a feature is a feature deciding its own wiring, which is how two
#    screens end up with two different instances of the same repository.
# ---------------------------------------------------------------------------
hits=$(code_grep 'KVDependencyKey' --include="*.swift" Core Domain Data Features Modules App)
if [ -n "$hits" ]; then
    fail "A dependency key is declared outside DI/" "$hits"
else
    pass "All dependency keys live in DI/"
fi

# ---------------------------------------------------------------------------
# 9. No empty folders.
#    A folder left behind after its contents moved is a claim about the
#    architecture that is no longer true. `Domain/Errors/` survived here for a
#    while after AppError moved to Core/, and it read as "domain errors live
#    here" to anyone opening the tree.
# ---------------------------------------------------------------------------
hits=$(find Core Domain Data DI DesignSystem Features Modules App "../${app}Tests" -type d -empty 2>/dev/null)
if [ -n "$hits" ]; then
    fail "Folder rỗng — dọn hoặc dùng đi" "$hits"
else
    pass "Không có folder rỗng"
fi

# ---------------------------------------------------------------------------
# 10. README.md tells the truth — about the tree, and about this script.
#     This is the drift that matters most, and the one nothing usually catches:
#     a rule file describing a layout the source no longer has teaches everyone
#     who reads it — human or agent — the wrong thing, before they ever look at
#     the code.
#
#     Two claims, because checking only the first one certifies the rest of the
#     sentence for free: README said "8 luật" for a while after rules 9 and 10
#     landed, and this very rule stayed green through it.
# ---------------------------------------------------------------------------
# Hai tầng cây: folder ở gốc repo (`MyApp/`, `MyAppTests/`) viết sát lề, và
# các tầng bên trong `MyApp/` thụt đúng hai space. So từng tầng với đĩa.
compare_tree() {
    local where="$1" documented="$2" actual="$3"
    local missing extra message=""
    missing=$(comm -23 <(echo "$actual") <(echo "$documented"))
    extra=$(comm -13 <(echo "$actual") <(echo "$documented"))
    [ -n "$missing" ] && message="$message$where — có trên đĩa nhưng README không nhắc: $(echo "$missing" | tr '\n' ' ')"$'\n'
    [ -n "$extra" ] && message="$message$where — README nhắc nhưng không có trên đĩa: $(echo "$extra" | tr '\n' ' ')"$'\n'
    printf '%s' "$message"
}

documented_root=$(grep -oE '^[A-Z][A-Za-z]*/' ../README.md | tr -d '/' | sort -u)
# Chỉ so folder *tầng*, và tầng luôn viết hoa (`MyApp`, `MyAppTests`, `Packages`).
# Folder viết thường — tools, config, docs, và những thứ repo app tự có như design,
# research, prototypes — không phải tầng: README chỉ nhận dòng viết hoa nên chúng
# không bao giờ được khai, và đếm chúng là fail một repo hoàn toàn đúng (đã gặp ở
# repo app đầu tiên init vào một folder có sẵn tài liệu nghiên cứu).
actual_root=$(cd .. && find . -maxdepth 1 -type d \
    -not -name '.*' -not -name 'tools' -not -name 'config' -not -name 'docs' \
    -not -name 'fastlane' -not -name 'build' -not -name '*.xcodeproj' \
    | sed 's|^\./||' | grep -E '^[A-Z]' | sort -u)
documented_layers=$(grep -oE '^  [A-Z][A-Za-z]*/' ../README.md | tr -d ' /' | sort -u)
actual_layers=$(find . -mindepth 1 -maxdepth 1 -type d -not -name '.*' | sed 's|^\./||' | sort -u)

message="$(compare_tree "gốc repo" "$documented_root" "$actual_root")$(compare_tree "$app/" "$documented_layers" "$actual_layers")"
if [ -n "$message" ]; then
    fail "README.md mô tả cấu trúc khác thực tế" "$message"
else
    pass "README.md khớp cấu trúc trên đĩa"
fi

# Số luật README hứa phải bằng số luật script thật sự có.
rule_count=$(grep -cE '^# [0-9]+\. ' "$self")
claimed=$(grep -oE '[0-9]+ luật' ../README.md | grep -oE '^[0-9]+' | sort -u)
if [ -n "$claimed" ] && [ "$claimed" != "$rule_count" ]; then
    fail "README.md nói sai số luật" \
        "README: $(echo "$claimed" | tr '\n' ' ')· check-arch.sh có $rule_count luật"
else
    pass "README.md nói đúng số luật ($rule_count)"
fi

# ---------------------------------------------------------------------------
# 11. Mọi View đều có `#Preview`.
#     Preview là cách rẻ nhất để nhìn thấy một màn ở trạng thái rỗng, lỗi, tên dài,
#     dark mode, và ở một ngôn ngữ khác — những trạng thái mà chạy app rất khó dựng
#     lại. Một View không có preview thì cách duy nhất để xem nó là build, chạy, đăng
#     nhập, bấm tới đúng chỗ; nên nó không được xem, nên nó hỏng lặng lẽ.
#
#     Chỉ soi file khai `struct X: View`. File chỉ có `ViewModifier` hay
#     `UIViewRepresentable` thì không tính — chúng không đứng một mình được.
# ---------------------------------------------------------------------------
missing_preview=""
for file in $(grep -rlE '^(public |internal |private |fileprivate )?struct [A-Za-z_][A-Za-z0-9_]*(<[^>]*>)? *:.*\bView\b' \
        --include="*.swift" Features Modules DesignSystem 2>/dev/null); do
    grep -q '#Preview' "$file" || missing_preview="$missing_preview$file"$'\n'
done
if [ -n "$missing_preview" ]; then
    fail "View không có #Preview" "$missing_preview" \
        "thêm #Preview kèm dữ liệu mock — Fixtures.swift đã có sẵn đơn hàng và user"
else
    pass "Mọi View đều có #Preview"
fi

# ---------------------------------------------------------------------------
# 12. Sheet là `.sheet` của hệ thống, và nó phải có nền presentation.
#     Hai nửa của cùng một lỗi, và cả hai đã xảy ra thật trong repo này.
#
#     Nửa thứ nhất — `overlay { scrim + content }` thay cho `.sheet`. Nó *trông*
#     đúng và thiếu hết những gì UIKit làm sẵn: gạt xuống để đóng, đà quán tính,
#     bàn phím đẩy sheet lên, VoiceOver coi phần dưới sheet là không chạm được,
#     `Reduce Motion`. Dựng lại từng cái đó là dựng lại
#     `UISheetPresentationController`. Ba lý do từng khiến người ta tránh `.sheet`
#     đều đã có lời giải trong repo: `sheetFitHeight()` cho chiều cao,
#     `sheetDragIndicator()` cho vạch kéo, và lớp mờ thì hệ thống tự vẽ.
#
#     Nửa thứ hai — `.sheet` mà không đặt nền presentation. Detent cao bằng nội
#     dung, nhưng tấm sheet còn dải safe area dưới (home indicator) mà nội dung
#     không với tới. Không đặt nền thì dải đó là màu hệ thống, và nó lộ ra thành
#     một vệt khác màu dưới đáy — nhìn như card bị hụt. Trên iOS 16.0
#     `sheetBackground` tự hạ xuống `.background`, nên gọi nó là an toàn ở mọi bản.
#
#     Luật suy từ source, không có danh sách tay: view do UIKit sở hữu — khai
#     `UIViewControllerRepresentable` / `UIViewRepresentable` — được miễn, vì
#     `ShareSheet` và `MailComposerView` mang chrome của UIKit và ta không sơn nó.
#
#     `.fullScreenCover` **không** bị kiểm ở đây: nó phủ kín màn nên không có dải
#     nào hở. Ngoại lệ đáng biết là màn có nền bằng **ảnh** — ảnh cần một nhịp để
#     giải mã, và trong nhịp đó thứ hiện ra là nền presentation; một màn có nền
#     bằng ảnh thì nên đặt nền presentation cùng màu với ảnh.
# ---------------------------------------------------------------------------
sheet_report=$(/usr/bin/python3 - <<'PYEOF'
import io, os, re, sys

roots = [r for r in ("Features", "Modules", "DesignSystem") if os.path.isdir(r)]
files = []
for root in roots:
    for dirpath, _, names in os.walk(root):
        files += [os.path.join(dirpath, n) for n in names if n.endswith(".swift")]

DECL = re.compile(
    r"^\s*(?:public |internal |private |fileprivate )?"
    r"(?:struct|final class|class) ([A-Za-z_][A-Za-z0-9_]*)(?:<[^>]*>)? *:([^{]*)"
)

app_views, uikit_owned = set(), set()
for f in files:
    for line in io.open(f, encoding="utf-8", errors="ignore"):
        m = DECL.match(line)
        if not m:
            continue
        name, conformances = m.group(1), m.group(2)
        if "Representable" in conformances:
            uikit_owned.add(name)
        elif re.search(r"\bView\b", conformances):
            app_views.add(name)
app_views -= uikit_owned

# Nền presentation đã được đặt, trực tiếp hay qua helper của DesignSystem.
BACKGROUND = re.compile(r"\.(sheetBackground|presentationBackground)\(")
# `.sheet` phải là **lời gọi** — `\.sheet\s*\(`. Bản đầu nhận cả `[({]` và nó
# khớp `switch viewModel.state.sheet {`, tức một property tên `sheet` trong
# `switch`, rồi báo `CreateVideoView` vi phạm trong khi màn đó dùng `.bottomSheet`
# đúng chuẩn. `.overlay` thì cả hai dạng đều là lời gọi thật.
PRESENT = re.compile(r"\.sheet\s*\(|\.overlay\s*[({]")

def strip_comments(lines):
    """Comment thành dòng rỗng — giữ nguyên số dòng để báo đúng vị trí.

    Luật này từng đỏ vì một **ví dụ trong doc comment** của chính
    View+SheetFitHeight.swift: khối swift trong docstring có một lời gọi sheet,
    và nó được đọc như code thật. Luật 4 đã bỏ qua comment từ đầu; luật này thì
    quên, và nó chỉ lộ ra ở repo mà tên View trong ví dụ có thật.

    (Docstring này cố tình không có dấu backtick: cả khối Python nằm trong một
    $(...) của bash, nên một backtick lẻ làm bash đi tìm dấu đóng và báo
    "unexpected EOF".)
    """
    out, in_block = [], False
    for line in lines:
        s = line.strip()
        if in_block:
            out.append("")
            if "*/" in s:
                in_block = False
            continue
        if s.startswith("/*"):
            out.append("")
            if "*/" not in s:
                in_block = True
            continue
        out.append("" if s.startswith("//") else line)
    return out


def block_after(lines, i):
    """Chuỗi từ dòng i tới khi ngoặc của modifier đó đóng lại."""
    depth, out = 0, []
    started = False
    for line in lines[i:]:
        out.append(line)
        for ch in line:
            if ch in "({":
                depth += 1
                started = True
            elif ch in ")}":
                depth -= 1
        if started and depth <= 0:
            break
    return "\n".join(out)

problems = []
for f in files:
    lines = strip_comments(io.open(f, encoding="utf-8", errors="ignore").read().split("\n"))
    for i, line in enumerate(lines):
        m = PRESENT.search(line)
        if not m:
            continue
        kind = "overlay" if ".overlay" in m.group(0) else "sheet"
        block = block_after(lines, i)
        used = {n for n in app_views if re.search(r"\b%s\s*\(" % re.escape(n), block)}
        sheets = {n for n in used if n.endswith("Sheet")}
        if kind == "overlay":
            if sheets:
                problems.append("%s:%d — %s dựng trong .overlay, phải qua .sheet/bottomSheet"
                                % (f, i + 1, ", ".join(sorted(sheets))))
        elif used and not BACKGROUND.search(block) and ".sheetFitHeight()" not in block:
            # Không có nền, và cũng không phải một sheet đã đo chiều cao — tức là
            # chưa đi qua bộ modifier nào của repo.
            problems.append("%s:%d — .sheet dựng %s mà không đặt nền presentation"
                            % (f, i + 1, ", ".join(sorted(used))))
        elif used and not BACKGROUND.search(block):
            problems.append("%s:%d — .sheet dựng %s có sheetFitHeight nhưng thiếu sheetBackground"
                            % (f, i + 1, ", ".join(sorted(used))))

print("\n".join(problems))
PYEOF
)
if [ -n "$sheet_report" ]; then
    fail "Sheet không đi qua .sheet, hoặc thiếu nền presentation" "$sheet_report" \
        "dùng .bottomSheet(isPresented:onDismiss:) — nó đã gắn sẵn cả bộ" \
        "hoặc tự xếp: .fixedSize → .sheetFitHeight() → .sheetDragIndicator() → .sheetBackground(...)"
else
    pass "Sheet đi qua .sheet và có nền presentation"
fi

# ---------------------------------------------------------------------------
# 13. Folder source và folder test là synchronized folder của Xcode.
#     Cả repo dựa trên điều này: file mới trong `MyApp/` tự vào target, không ai
#     phải kéo vào Xcode, và agent tạo file là xong. Một cú "Convert to Group"
#     trong Xcode biến folder về group kiểu cũ — build vẫn xanh với file đang có,
#     và file tạo sau đó lặng lẽ **không** được compile. Triệu chứng là "code có
#     đó mà compiler bảo không tìm thấy", cách xa nguyên nhân cả tuần.
# ---------------------------------------------------------------------------
synced=""
for dir in "$app" "${app}Tests"; do
    [ -d "../$dir" ] || continue
    grep -qE "/\* $dir \*/ = \{" "$pbxproj" || { synced="$synced$dir: không có trong project"$'\n'; continue; }
    awk -v d="/* $dir */ = {" 'index($0, d) { getline; print; exit }' "$pbxproj" \
        | grep -q 'isa = PBXFileSystemSynchronizedRootGroup' \
        || synced="$synced$dir: là group thường, không phải synchronized folder"$'\n'
done
if [ -n "$synced" ]; then
    fail "Folder source không còn là synchronized folder" "$synced" \
        "Xcode → chọn folder → File Inspector → Convert to Folder"
else
    pass "$app/ và ${app}Tests/ là synchronized folder"
fi

# ---------------------------------------------------------------------------
# 14. Màn nào cũng vuốt back được (NAV-03).
#     iOS 26+ cho vuốt back từ bất kỳ đâu trên màn, iOS cũ thì từ mép trái. Ba cách
#     hay giết cử chỉ đó một cách lặng lẽ: ẩn nút back bằng
#     `navigationBarBackButtonHidden(true)`, tự sờ vào recognizer của UIKit, và tắt
#     cả stack bằng `interactivePopEnabled: false`. Ẩn bar thì dùng
#     `.toolbar(.hidden, for: .navigationBar)` — KVRouterKit giữ swipe cho trường hợp đó.
#     Màn thật sự không được back (đang thanh toán, đang ghi) thì chặn bằng
#     `willPop(from:to:)` của middleware, hoặc ghi `nav03-exempt: <lý do>` trên cùng dòng.
# ---------------------------------------------------------------------------
hits=$(code_grep 'navigationBarBackButtonHidden\(true\)|interactive(Content)?PopGestureRecognizer|interactivePopEnabled: *false' \
        --include="*.swift" Features Modules App DesignSystem | grep -v 'nav03-exempt' || true)
if [ -n "$hits" ]; then
    fail "Màn có thể mất back swipe (NAV-03)" "$hits" \
        "ẩn bar bằng .toolbar(.hidden, for: .navigationBar); chặn pop bằng willPop của middleware"
else
    pass "Không màn nào tự tắt back swipe"
fi

# ---------------------------------------------------------------------------
# 15. Feature bố cục theo chỗ có, không theo thiết bị (IPAD-01).
#     `UIScreen.main.bounds` là kích thước *màn*, không phải *cửa sổ*: trên iPad
#     Split View nó trả 1376pt cho một cửa sổ rộng 440pt, và layout tràn ra ngoài.
#     `userInterfaceIdiom == .pad` thì cho một cửa sổ ⅓ bố cục iPad. Cả hai đều
#     trông đúng khi thử trên iPhone, nên không ai thấy cho tới khi có người dùng
#     iPad — và Apple đã deprecate `UIScreen.main` từ iOS 16 vì đúng lý do đó.
#     Thay bằng `@Environment(\.appLayout)` / `horizontalSizeClass` / `onGeometryChange`.
#     Chỉ soi Features/: DesignSystem được đo màn ở chỗ có lý do (trần sheet, scale).
#     Ngoại lệ thật (vd. phân tích tính năng theo loại máy) ghi `ipad-exempt: <lý do>`.
# ---------------------------------------------------------------------------
hits=$(code_grep 'UIScreen\.main|userInterfaceIdiom' --include="*.swift" Features Modules | grep -v 'ipad-exempt' || true)
if [ -n "$hits" ]; then
    fail "Feature bố cục theo màn/thiết bị thay vì cửa sổ (IPAD-01)" "$hits" \
        "đọc @Environment(\\.appLayout) hoặc horizontalSizeClass; đo container bằng onGeometryChange"
else
    pass "Feature không đọc UIScreen.main hay userInterfaceIdiom"
fi

# ---------------------------------------------------------------------------
# 16. Chuyển động dùng token `AppMotion`, như màu dùng `AppColor`.
#     Mười màn viết mười cặp số `.spring(response: 0.3, dampingFraction: 0.8)`,
#     `.easeInOut(duration: 0.25)` khác nhau là app "giật" theo mười kiểu, và đổi
#     cảm giác cả app là sửa mười chỗ. Token còn mang sẵn Reduce Motion
#     (`withAppAnimation`, `.appAnimation`) — số viết tay thì không.
#     Chỉ soi dòng có animation (`withAnimation`, `.animation(`, `Animation.`,
#     `transaction`) trong Features/ — `.linear` của gradient không dính.
#     Ngoại lệ thật ghi `motion-exempt: <lý do>`.
# ---------------------------------------------------------------------------
hits=$(code_grep '(withAnimation|\.animation\(|Animation\.|[Tt]ransaction).*\.(spring|interpolatingSpring|easeIn|easeOut|easeInOut|linear|bouncy|snappy|smooth)\b' \
        --include="*.swift" Features Modules | grep -v 'motion-exempt' || true)
if [ -n "$hits" ]; then
    fail "Animation viết số tay thay vì token AppMotion" "$hits" \
        "dùng AppMotion.quick / .standard / .emphasized / .fade qua withAppAnimation hoặc .appAnimation(_:value:)"
else
    pass "Animation trong Features đi qua AppMotion"
fi

# ---------------------------------------------------------------------------
# 17. Module là một khối đóng: ngoài vào qua cửa, trong không với ra app.
#     Feature lớn (Map, Editor, Sync…) tách thành `Modules/<Name>/` có Domain, Data,
#     UI riêng và một file cửa `<Name>Module.swift`. Nó chỉ dùng lại được, sửa được
#     và mở rộng được khi hai chiều sau còn đúng — và cả hai đều hỏng lặng lẽ, vì
#     mọi file cùng một module Swift thấy nhau mà không cần import:
#
#     a) Module không biết app: không dùng type khai trong Features/, App/, Data/,
#        DI/ của app, hay trong module khác. Một `MapViewModel` gọi
#        `OrderRepository` là module không bê sang app khác được nữa.
#     b) Data/ và UI/ của module là việc riêng của nó: ngoài chính module chỉ cửa
#        `<Name>Module.swift` và Domain/ được dùng; DI/ được nhắc Data/ để dựng live
#        value. Feature gọi thẳng `MapKitPlacesClient` là đã bỏ
#        qua protocol ở Domain của module — chỗ duy nhất cho phép thay MapKit bằng
#        Google Maps mà không sửa feature.
#     c) Domain/ của module không biết Data/ của nó (đảo phụ thuộc, như luật 2).
#
#     Suy từ source như luật 2–3: đọc tên type khai trong từng folder rồi tìm chúng
#     ở nơi không được biết. Không có Modules/ thì luật này không có gì để kiểm.
# ---------------------------------------------------------------------------
if [ -d Modules ]; then
    module_hits=""
    app_types=$(declared_types Features; declared_types App; declared_types Data; declared_types DI)
    app_types=$(echo "$app_types" | sed '/^$/d' | sort -u)
    for module in Modules/*/; do
        module="${module%/}"
        name="$(basename "$module")"
        # a) module → app, và module → module khác
        other_modules=$(for other in Modules/*/; do
            other="${other%/}"; [ "$other" = "$module" ] || declared_types "$other"
        done | sed '/^$/d' | sort -u)
        found=$(uses_of "$(printf '%s\n%s' "$app_types" "$other_modules" | sed '/^$/d')" "$module")
        [ -n "$found" ] && module_hits="$module_hits$name dùng type của app/module khác:"$'\n'"$found"$'\n'
        # b) ai ngoài module (trừ DI/) dùng Data/ hay UI/ của nó — phải đi qua cửa
        #    `<Name>Module.swift`. Stub/InMemory/Fake được miễn: preview và test cần.
        module_inner=$( { declared_types "$module/Data"; declared_types "$module/UI"; } 2>/dev/null \
            | sed '/^$/d' | grep -vE '^(Stub|InMemory|Fake)' | sort -u || true)
        [ -n "$module_inner" ] || continue
        outside=$(ls -d Core Domain Data DesignSystem Features App Modules/*/ 2>/dev/null \
            | sed 's|/$||' | grep -vx "$module")
        found=$(uses_of "$module_inner" $outside)
        [ -n "$found" ] && module_hits="$module_hits$name/Data|UI bị dùng ngoài module (đi qua ${name}Module):"$'\n'"$found"$'\n'
        # c) Domain của module không biết Data/UI của nó — như luật 2 của app
        [ -d "$module/Domain" ] || continue
        found=$(uses_of "$module_inner" "$module/Domain")
        [ -n "$found" ] && module_hits="$module_hits$name/Domain dùng type trong $name/Data|UI:"$'\n'"$found"$'\n'
    done
    if [ -n "$module_hits" ]; then
        fail "Module không còn là khối đóng" "$module_hits" \
            "feature dùng module qua <Name>Module.swift và protocol ở Modules/<Name>/Domain" \
            "module cần gì của app thì khai protocol trong Domain của nó, app hiện thực ở DI/"
    else
        pass "Module chỉ vào qua cửa và không với ra app ($(ls -d Modules/*/ | wc -l | tr -d ' ') module)"
    fi
else
    pass "Không có Modules/ — luật 17 không có gì để kiểm"
fi

echo
if [ "$failures" -gt 0 ]; then
    printf '\033[31m%d architecture rule(s) violated.\033[0m\n' "$failures"
    exit 1
fi
printf '\033[32mArchitecture rules OK.\033[0m\n'
