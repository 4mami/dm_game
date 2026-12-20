#!/usr/bin/env bash
# Stop フック: コードや設定を変更したのにドキュメントを変更していない場合、
# ドキュメント更新の要否を確認するよう Claude に差し戻す。
#
# - ドキュメント: CLAUDE.md、README.md、docs/ 配下
# - 判定対象: コミットされていない変更(未追跡ファイルを含む)
# - 同じ変更内容に対しては 1 回だけ差し戻す(指紋を .git/ に保存する)
set -u

input="$(cat)"

# 差し戻し後の再停止では何もしない(無限ループ防止)
if printf '%s' "$input" | grep -Eq '"stop_hook_active"[[:space:]]*:[[:space:]]*true'; then
  exit 0
fi

cd "${CLAUDE_PROJECT_DIR:-.}" || exit 0
git rev-parse --is-inside-work-tree >/dev/null 2>&1 || exit 0

is_doc() {
  case "$1" in
    CLAUDE.md | README.md | docs/*) return 0 ;;
    *) return 1 ;;
  esac
}

code_files=()
doc_changed=0
while IFS= read -r -d '' entry; do
  status="${entry:0:2}"
  path="${entry:3}"
  # リネーム・コピーは移動元のパスが次の要素に続くので読み飛ばす
  case "$status" in
    R* | C*) IFS= read -r -d '' _ ;;
  esac
  if is_doc "$path"; then
    doc_changed=1
  else
    code_files+=("$path")
  fi
done < <(git status --porcelain -z -uall)

# コードの変更がない、またはドキュメントも変更済みなら何もしない
if [ "${#code_files[@]}" -eq 0 ] || [ "$doc_changed" -eq 1 ]; then
  exit 0
fi

# 変更内容の指紋。前回差し戻したときと同じなら何もしない
fingerprint="$(
  {
    git status --porcelain -uall
    git diff HEAD 2>/dev/null
    for f in "${code_files[@]}"; do
      [ -f "$f" ] && sha256sum -- "$f"
    done
  } | sha256sum | cut -d' ' -f1
)"
state_file="$(git rev-parse --git-path claude-docs-check)"
if [ -f "$state_file" ] && [ "$(cat "$state_file")" = "$fingerprint" ]; then
  exit 0
fi
printf '%s\n' "$fingerprint" >"$state_file"

# JSON 文字列に埋め込むため、バックスラッシュと二重引用符をエスケープする
list=""
for f in "${code_files[@]}"; do
  escaped="$(printf '%s' "$f" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g')"
  list="${list}- ${escaped}\\n"
done
reason="コードや設定が変更されていますが、ドキュメント(CLAUDE.md、README.md、docs/)は変更されていません。変更されたファイル:\\n${list}関連するドキュメントの更新が必要か確認し、必要なら更新してください。特に CLAUDE.md の「現状」「次のタスク」「未決事項」が作業結果と合っているか確認してください。不要なら更新せず、その判断をユーザーに一言伝えて終了してください。"

printf '{"decision":"block","reason":"%s"}\n' "$reason"
exit 0
