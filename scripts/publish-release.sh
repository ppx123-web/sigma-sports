#!/usr/bin/env bash
set -euo pipefail

# Only the trusted release job has a token with write access.
version=$(sed -nE 's/^version: ([0-9]+\.[0-9]+\.[0-9]+)\+[0-9]+$/\1/p' apps/rally_android/pubspec.yaml)
[[ -n "$version" ]] || { echo "Missing app version" >&2; exit 1; }
base="v$version"
published=$(gh api --paginate "repos/$GH_REPO/releases?per_page=100" \
  --jq '.[] | select(.draft == false) | .tag_name')
has_release() { grep -Fxq "$1" <<< "$published"; }

if [[ "$GITHUB_REF" == refs/heads/main ]]; then
  # An old run must not replace the latest download after main has advanced.
  head=$(gh api "repos/$GH_REPO/commits/main" --jq .sha)
  if [[ "$head" != "$GITHUB_SHA" ]]; then
    echo "Skipping a superseded main build."
    exit 0
  fi
  tag=$base
  if has_release "$base"; then
    # Rerunning a published build must never replace its signing identity.
    if [[ "$(gh api "repos/$GH_REPO/commits/$base" --jq .sha)" == "$GITHUB_SHA" ]]; then
      echo "$base already published."
      exit 0
    fi
    tag="$base-build.$GITHUB_RUN_NUMBER"
  fi
  target=(--target "$GITHUB_SHA")
elif [[ "$GITHUB_REF" == refs/tags/v* ]]; then
  tag=$GITHUB_REF_NAME
  target=(--verify-tag)
else
  echo "Not a release ref." >&2
  exit 1
fi

if has_release "$tag"; then
  echo "$tag already published."
  exit 0
fi

cat > dist/release/notes.md <<EOF
- Android ARM64 预览版使用独立包名和临时签名。不同构建可能无法覆盖升级，请先保留本机数据。
- macOS 12 及以上版本支持 Apple Silicon 和 Intel。解压 ZIP 后打开 Sigma Sports.app。应用尚未经过 Apple 公证。
- 安装包不附带个人密钥或示例视频。完整许可见 LICENSE，下载后可用 SHA256SUMS 校验。

[构建记录]($GITHUB_SERVER_URL/$GH_REPO/actions/runs/$GITHUB_RUN_ID) · [源码]($GITHUB_SERVER_URL/$GH_REPO/tree/$GITHUB_SHA)
EOF

# gh first uploads all assets to a draft, then publishes the complete release.
cd dist/release
gh release create "$tag" "${target[@]}" --latest \
  --title "Sigma Sports $tag" --notes-file notes.md \
  Sigma-Sports-Android-arm64-preview.apk Sigma-Sports-macOS.zip SHA256SUMS LICENSE
