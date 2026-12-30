# 给帮忙上传 GitHub 的人

这个文件夹已经是可以直接上传的仓库根目录，不需要再编译。请把本目录内容上传到一个新的 GitHub 仓库（建议公开，名称 `GptNetFix`）；并把 `release\GptNetFix-Setup-1.0.7.exe` 附加到 `v1.0.7` 的 GitHub Release。

## 方式 A：用 Git 命令行（推荐）

```powershell
cd GptNetFix
git init -b main
git add .
git commit -m "Release GptNetFix v1.0.7"
git remote add origin https://github.com/<你的用户名>/GptNetFix.git
git push -u origin main
git tag v1.0.7
git push origin v1.0.7
```

然后在 GitHub 仓库网页：

1. 打开 **Releases → Draft a new release**。
2. 选择或新建标签 `v1.0.7`，标题填 `GptNetFix 1.0.7`。
3. 上传 `release\GptNetFix-Setup-1.0.7.exe`。
4. 内容可直接用 `release\RELEASE_NOTES.md`，发布即可。

## 方式 B：只通过网页上传

1. GitHub 右上角 **New repository** → 名称 `GptNetFix` → 创建。
2. 在空仓库选 **uploading an existing file**，把本目录内的全部文件和子目录拖进去（不要上传外层 zip），提交到 `main`。
3. 进 **Releases → Draft a new release**，标签 `v1.0.7`，把 `release\GptNetFix-Setup-1.0.7.exe` 拖到附件区，正文粘贴 `release\RELEASE_NOTES.md`，发布。

## 提醒

- 不要上传你电脑上的 `%LOCALAPPDATA%\GptNetFix` 日志、`build\*.log` 或临时文件；本压缩包已经清理掉这些。
- `release\SHA256SUMS.txt` 里有安装包 SHA-256，可附在 Release 正文。
- 建议仓库 About 填写：`Windows per-app network fix for ChatGPT voice, Codex and Skydive on Clash rule mode without TUN.`
- Topics 建议：`chatgpt`, `codex`, `skydive`, `clash`, `windows`, `proxybridge`, `network-fix`。
- 上传完成后，可以删掉本文件 `UPLOAD_TO_GITHUB.md`；保留也无害。
