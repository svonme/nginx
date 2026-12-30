# OpenResty Nginx 镜像

本仓库构建并发布基于 `openresty/openresty:1.31.9.1-2-bookworm` 的 Nginx 镜像。镜像内置主配置、错误页面和公共配置片段，并从 `/works/vhost/*.conf` 加载运行时虚拟主机配置。

## 本地构建

在仓库根目录运行：

```bash
docker build -t svon-nginx:local .
```

## 添加虚拟主机并运行

镜像不会内置业务虚拟主机。先创建一个最小配置，确认容器可以启动：

```bash
mkdir -p vhost
cat > vhost/default.conf <<'EOF'
server {
    listen 80 default_server;
    server_name _;
    default_type text/plain;

    location / {
        return 200 "OpenResty is running\n";
    }

    include /usr/local/openresty/nginx/snippets/error_pages.conf;
}
EOF
```

启动容器并将本地虚拟主机目录挂载到配置中使用的 `/works/vhost`：

```bash
docker run -d \
  --name svon-nginx \
  --restart unless-stopped \
  -p 8080:80 \
  -v "$PWD/vhost:/works/vhost:ro" \
  svon-nginx:local
```

访问 `http://localhost:8080/`，预期会返回 `OpenResty is running`。检查配置并查看错误日志：

```bash
docker exec svon-nginx openresty -t
docker exec svon-nginx tail -f /usr/local/openresty/nginx/logs/error.log
```

修改已挂载的虚拟主机配置后，先运行配置检查，再重载 Nginx：

```bash
docker exec svon-nginx openresty -t
docker exec svon-nginx openresty -s reload
```

镜像声明了 80 和 443 端口。上面的示例只监听 HTTP；启用 HTTPS 时，需要在虚拟主机中配置 `listen 443 ssl`，并挂载证书文件到容器中，再在 `ssl_certificate` 和 `ssl_certificate_key` 中填写容器内路径。

## 从 GHCR 使用

推送到 `master` 分支后，GitHub Actions 会构建并发布 `ghcr.io/svonme/nginx`，标签包括 `latest` 和 `YYYYMMDD-SHA前8位`。构建时执行 `openresty -t`；在构建机上的配置检查不能证明 CentOS 7 的 3.10 内核一定可运行，仍需在目标宿主机验证。拉取并运行：

```bash
docker pull ghcr.io/svonme/nginx:latest

docker run -d \
  --name svon-nginx \
  --restart unless-stopped \
  -p 8080:80 \
  -v "$PWD/vhost:/works/vhost:ro" \
  ghcr.io/svonme/nginx:latest
```

若 GHCR 软件包设为私有，拉取前先使用有读取权限的 GitHub 凭据执行 `docker login ghcr.io`。

## Lua 环境变量

主配置允许以下环境变量传递给 OpenResty worker，供 Lua 代码读取：`MYSQL_HOST`、`MYSQL_PORT`、`MYSQL_DATABASE`、`MYSQL_USER`、`MYSQL_PASSWORD`、`MYSQL_CHARSET`、`MYSQL_TIMEOUT`、`MYSQL_MAX_PACKET_SIZE`、`MYSQL_POOL_SIZE`、`MYSQL_POOL_BACKLOG`、`MYSQL_POOL_IDLE_TIMEOUT`。启动容器时可用 `-e KEY=value` 或 `--env-file` 传入需要的值。

## Snippets 公共配置

镜像中 `snippets/` 目录的文件安装在 `/usr/local/openresty/nginx/snippets/`。主配置会自动在 `http` 上下文加载 `map.conf`；其余文件按需由虚拟主机通过绝对路径 `include`。注意各文件要求的 Nginx 配置上下文不同：

| 文件 | 功能与使用位置 |
| --- | --- |
| `map.conf` | 定义 `$cors_origin`（HTTP/HTTPS 来源和符合格式的 Chrome 扩展来源）及 `$block_ua`（常见下载器、脚本客户端等 User-Agent 标记）。由主配置自动加载；`$block_ua` 只提供变量，是否拦截由虚拟主机决定。 |
| `error_pages.conf` | 将 404、500、502、503、504 指向镜像内的 `view/html/404.html` 和 `view/html/50x.html`。在 `server` 上下文 include。 |
| `proxy_headers.conf` | 设置 Host、协议、端口、客户端 IP 和转发链等代理请求头。在反向代理的 `location` 上下文 include。 |
| `proxy_cors.conf` | 处理 OPTIONS 预检、设置 CORS 响应头，并隐藏后端返回的重复 CORS 头。在需要 CORS 的 `location` 上下文 include。配置会回显 HTTP/HTTPS 来源，并允许匹配格式的 Chrome 扩展来源。 |
| `static_cache.conf` | 定义 `.mjs` 和常见静态资源的 `location`，设置 30 天过期时间、CORS 头及文件不存在时的 404 响应。在 `server` 上下文 include；对应请求由 Nginx 从本地静态目录读取。 |

例如，反向代理位置可以这样复用公共请求头配置：

```nginx
location /api/ {
    proxy_pass http://backend:8080;
    include /usr/local/openresty/nginx/snippets/proxy_headers.conf;
    include /usr/local/openresty/nginx/snippets/proxy_cors.conf;
}
```
