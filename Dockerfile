FROM openresty/openresty:1.31.9.1-2-bookworm AS nginx
WORKDIR /works

RUN mkdir -p /works/logs \
    && mkdir -p /works/src/controller \
    && mkdir -p /works/vhost \
    && mkdir -p /usr/local/openresty/nginx/vhost \
    && mkdir -p /usr/local/openresty/lua/src/controller
    

COPY view /usr/local/openresty/nginx/view

# Install shared snippets used by the base configuration and vhosts.
COPY snippets /usr/local/openresty/nginx/snippets
COPY nginx.conf /usr/local/openresty/nginx/conf/nginx.conf

RUN openresty -t

EXPOSE 80 443
