# Docker / NAS 部署说明

这个项目的图片读取、像素化、调色和导出都在用户浏览器中完成，三个页面也都可以静态生成。Docker 构建阶段使用 Next.js 生成静态文件，最终运行镜像只保留 Nginx，不运行 Node.js 服务。

## 端口映射

| NAS / 主机 | 容器 | 协议 | 用途 |
|---|---|---|---|
| `${PERLER_BEADS_PORT:-3000}` | `3000` | TCP | Web 页面、静态资源和 PWA 文件 |

默认配置等价于：

```text
0.0.0.0:3000  ->  container:3000/tcp
```

- 局域网访问地址：`http://NAS_IP:3000`
- 如果 NAS 的 `3000` 已被占用，把 `.env` 中的 `PERLER_BEADS_PORT` 改成其他空闲端口，例如 `8088`；此时访问 `http://NAS_IP:8088`。
- 容器内部端口固定为 `3000`，一般不要修改。
- 不需要任何 UDP 端口。
- 仓库根目录原有的 `server.js` 是未被 `npm start` 使用的本地自签名 HTTPS 开发服务，硬编码为 `3001`。生产镜像不会运行它，因此不要映射 `3001`。

## 文件夹与卷映射

**没有必需的 NAS 文件夹映射，也没有 Docker 数据卷。** 这是项目的数据模型决定的，并非配置遗漏。

| 数据 | 实际保存位置 | 是否映射到 NAS |
|---|---|---|
| 用户选择的原图 | 当前浏览器内存 | 不需要 |
| 色板偏好、专注模式进度 | 当前浏览器的 `localStorage` | 不需要 |
| 导出的图纸、清单和图片 | 用户设备的浏览器下载目录 | 不需要 |
| 数据库、账号和上传文件 | 项目没有这些服务端数据 | 不需要 |
| TLS 证书 | NAS 的证书管理器/反向代理 | 不映射进容器 |
| Nginx 临时文件 | Compose 创建的内存盘 `/tmp` | 不需要，重启即清空 |

Compose 将容器根文件系统设为只读，并只给 `/tmp` 一个 16 MiB 的临时内存盘。请不要自行挂载 `/usr/share/nginx/html`，否则会遮住镜像中已经构建好的页面和 PWA 文件。

浏览器存储按“协议 + 域名/IP + 端口”隔离。更换 `http/https`、域名、IP 或端口后，浏览器会把它视为另一个站点，旧的 `localStorage` 不会自动出现在新地址下。容器重建本身不会影响浏览器里的这些数据。

## 自动构建镜像

每次向个人仓库的 `master` 或 `main` 分支推送代码，GitHub Actions 都会自动构建并发布以下镜像：

```text
ghcr.io/panda-995/perler-beads:latest
```

该镜像同时包含 `linux/amd64` 和 `linux/arm64`，适用于常见的 x86-64 和 ARM64 NAS。工作流也支持在 GitHub Actions 页面手动运行。

如果 GHCR 包保持私有，NAS 首次拉取前先登录镜像仓库：

```bash
docker login ghcr.io -u Panda-995
```

在密码提示处输入一个仅含 `read:packages` 权限的 GitHub 令牌。登录信息由 NAS 的 Docker 凭据存储管理，不需要写入 `.env` 或 Compose 文件；不要把令牌提交到仓库。

## 命令行部署

把已经 Docker 化的个人仓库克隆到 NAS，例如群晖的：

```bash
cd /volume1/docker
git clone https://github.com/Panda-995/perler-beads.git
cd perler-beads
```

复制端口配置并拉取自动构建的 `latest` 镜像：

```bash
cp .env.example .env
docker compose pull
docker compose up -d
```

检查状态和日志：

```bash
docker compose ps
docker compose logs -f --tail=100 perler-beads
```

健康状态通常会在 10～40 秒内变成 `healthy`。首次启动需要下载镜像，实际耗时取决于 NAS 网络。

如果希望在 NAS 上从源码构建，不先拉取镜像，运行 `docker compose up -d --build`。首次本地构建需要下载 Node/Nginx 基础镜像和 npm 依赖，会比直接拉取镜像更慢。

## NAS 图形界面部署

群晖 Container Manager、威联 Container Station 或其他支持 Compose 的界面可以按以下方式部署：

1. 把个人仓库克隆或下载到 NAS。
2. 新建“项目”或“应用”，选择项目根目录中的 `docker-compose.yml`。
3. 如需更改端口，在同一目录创建 `.env`，内容参考 `.env.example`。
4. 拉取镜像并启动项目。
5. 确认容器健康检查正常，再配置反向代理。

如果 NAS 界面只接受镜像地址，填写 `ghcr.io/panda-995/perler-beads:latest`，容器端口填写 `3000/TCP`，不添加文件夹映射。

## HTTPS 与反向代理

通过 HTTP 可以使用主要图像功能，但 PWA 安装、Service Worker 和相机功能在非 `localhost` 环境通常要求可信 HTTPS。推荐由 NAS 反向代理终止 TLS：

```text
https://beads.example.com:443  ->  http://127.0.0.1:3000
```

建议：

- 仅通过反向代理开放时，把 `.env` 改成 `PERLER_BEADS_BIND=127.0.0.1`。
- 证书由 NAS 证书管理器维护，不要向容器挂载 `certificates` 目录。
- 使用独立域名或子域名并代理到站点根路径；PWA 资源以 `/` 为根，不建议放在 `/perler-beads/` 这类子路径。
- 如果保留 `0.0.0.0` 供局域网直连，请用 NAS 防火墙限制来源，不要把 `3000` 端口直接转发到公网。

原项目包含一段把自定义域名强制跳转到作者官网的浏览器逻辑。本次 Docker 化已移除该强制跳转，否则 `172.16.0.0/12`、IPv6 和自定义反向代理域名都无法正常自托管；页面中的作者链接、署名和捐赠入口没有因此删除。

## 更新、停止与备份

拉取自动构建的最新镜像并重建容器：

```bash
docker compose pull
docker compose up -d
```

停止并删除容器：

```bash
docker compose down
```

项目没有服务端业务数据卷，所以无需备份容器目录。若要保留浏览器中的专注模式进度，应保持站点访问地址不变，并避免清除该站点的浏览器数据。

## 架构与安全说明

- 构建镜像使用 `node:22-bookworm-slim`，运行镜像使用官方 `nginx:stable-alpine`；两者均支持常见的 `amd64` 与 `arm64` NAS，Compose 会自动使用本机架构。
- 最终镜像只包含静态导出文件和 Nginx，不包含 Node.js、npm 依赖或 Next.js 服务端。这也避免把上游锁定的旧版 Next.js 服务端漏洞暴露在 NAS 运行时。
- Nginx 以非 root 用户运行；Compose 启用只读根文件系统、`no-new-privileges` 并移除全部 Linux capabilities。
- 构建仍需联网下载 npm 依赖。项目已改用系统字体，构建不再额外访问 Google Fonts。
- 项目采用 AGPL-3.0。若修改后通过网络向他人提供服务，请保留许可证与版权声明，并按许可证要求向用户提供对应源代码。

## 文件说明

| 文件 | 作用 |
|---|---|
| `Dockerfile` | Next.js 静态构建 + Nginx 最小运行镜像 |
| `nginx.conf` | 静态路由、PWA 缓存策略、健康端点和安全响应头 |
| `docker-compose.yml` | NAS 端口、重启策略、只读文件系统和安全选项 |
| `.env.example` | 主机监听地址与端口示例 |
| `.dockerignore` | 缩小构建上下文，排除本地缓存、环境文件和证书 |
| `next.config.ts` | 开启静态导出、尾斜杠路由和无服务端图片优化 |
| `.github/workflows/docker-publish.yml` | 自动构建 `amd64/arm64` 镜像并发布 `latest` 标签 |
