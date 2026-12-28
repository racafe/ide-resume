# syntax=docker/dockerfile:1
# IDE resume (Astro, @astrojs/node standalone: SSR + /api/chat) for Coolify.
# Built on technit-build and pushed to technit-registry; the hosting server only pulls it.
# GEMINI_* and CHAT_RATE_LIMIT_* are read at runtime, so no build args are needed.
# Pin the exact Node patch: the floating node:22 tag stays cached on the build server and
# image scans flag the old Node binary and Debian packages. Bump this on each Node 22 release.
ARG NODE_IMAGE=node:22.24.0-bookworm-slim
FROM ${NODE_IMAGE} AS build
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --no-audit --no-fund
COPY . .
RUN npm run build

FROM ${NODE_IMAGE} AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN --mount=type=cache,target=/root/.npm npm ci --omit=dev --no-audit --no-fund

FROM ${NODE_IMAGE}
WORKDIR /app
ENV NODE_ENV=production HOST=0.0.0.0 PORT=4321
# The server only runs `node`. npm, corepack and yarn ship their own dependency trees
# (pacote, sigstore, brace-expansion, picomatch, ip-address...), which image scans flag.
RUN rm -rf /usr/local/lib/node_modules /usr/local/bin/npm /usr/local/bin/npx \
    /usr/local/bin/corepack /usr/local/bin/yarn /usr/local/bin/yarnpkg /opt/yarn-v*
COPY --from=deps /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY package.json ./
EXPOSE 4321
HEALTHCHECK --interval=30s --timeout=5s --start-period=10s \
  CMD node -e "fetch('http://127.0.0.1:'+(process.env.PORT||4321)+'/').then(r=>process.exit(r.ok?0:1)).catch(()=>process.exit(1))"
CMD ["node", "dist/server/entry.mjs"]
