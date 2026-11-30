# CrossDrop

自托管的跨设备文件中转站。用浏览器上传文件，再通过六位配对码、链接或二维码在另一台设备上下载。服务端使用 Go，前端使用 React 和 TypeScript。

- 多文件传输和分块上传。重新打开相同地址并选择相同文件，可接着上传已保存的分块。
- 合并后校验 SHA-256。下载支持 HTTP Range。
- 发送与接收权限分开，房间可主动关闭，过期文件自动清理。

## 本地启动

需要 Docker 和 Docker Compose。

```sh
docker compose up -d --build crossdrop
```

打开 [http://localhost:8787](http://localhost:8787)。上传文件会自动创建房间。在接收页输入配对码，或使用生成的接收链接。

## 跨网络传输

需要临时在外网测试时，使用 Cloudflare Quick Tunnel。

```sh
docker compose --profile public up -d --build
docker compose logs --tail 80 cloudflared
```

从日志取得临时 HTTPS 地址。发送端和接收端都通过这个地址打开页面，再生成或使用配对码、链接或二维码。主机须保持运行。隧道重启可能生成新地址，浏览器按网址保存发送凭证。长期部署应使用自己的固定 HTTPS 入口。可选的 `compose.proxy.yaml` 仅给连接器配置代理，使用时先在 `.env` 中填写自己的 `CROSSDROP_PROXY_URL`。

## Windows 双击启动

在 Windows 上双击仓库根目录的 `start-windows.bat` 即可，也可以使用中文名入口 `启动CrossDrop.cmd`（同一个启动器）。脚本检查 Docker（未运行时尝试启动 Docker Desktop 并等待就绪），读取 `.env` 选择连接器模式，启动服务与 Cloudflare 隧道，验证公网地址后写入 `PUBLIC_URL.txt` 并打开默认浏览器；每次启动会追加记录到 `logs/startup.log`。

- 直连模式：`.env` 中没有 `CROSSDROP_PROXY_URL`（或值为空），连接器自动选择协议直连 Cloudflare。
- 专用代理模式：`.env` 中填写 `CROSSDROP_PROXY_URL`，脚本改用 `compose.proxy.yaml` 让连接器走代理。
- 可以用 `.env` 的 `CROSSDROP_TUNNEL_MODE=direct` 或 `CROSSDROP_TUNNEL_MODE=proxy` 显式指定模式；`direct` 优先于代理地址，`proxy` 需要有效的 `CROSSDROP_PROXY_URL`，其余值视为配置错误。
- 若 `PUBLIC_URL.txt` 中保存的地址已失效，脚本会重启连接器一次、取得新地址后保存并打开。
- `.env` 支持 LF 与 CRLF 换行，值可以带引号；地址无效（scheme 或主机不对）时脚本报错退出。

## 数据与访问

服务默认只在主机的 `127.0.0.1:8787` 监听。文件经部署者主机中转并保存在 `./data`，部署者可以读取磁盘中的文件。配对码或接收链接可以访问房间文件，适合与信任的人分享。默认房间保留 24 小时，单文件上限 10 GiB，登记总量上限 50 GiB。合并时需为分块和最终文件同时预留磁盘空间。可复制 `.env.example` 为 `.env` 调整限制。

## 开发与验证

```sh
go test ./cmd/server
go vet ./cmd/server
npm --prefix web ci
npm --prefix web run build
node scripts/smoke.mjs
```

Docker 构建会运行 Go 测试和前端构建。Smoke test 需要先启动本地服务，通过 `BASE_URL` 可指定其他测试入口。后端测试覆盖房间权限、分块校验、重启恢复和清理逻辑。

## 许可证

[MIT](LICENSE)
