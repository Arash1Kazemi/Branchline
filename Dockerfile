FROM public.ecr.aws/docker/library/node:24-alpine AS deps
WORKDIR /app
COPY package*.json ./
RUN npm ci --no-fund --no-audit
FROM deps AS build
COPY api ./api
COPY web ./web
ENV NEXT_TELEMETRY_DISABLED=1
RUN npm run build
FROM deps AS production
RUN npm prune --omit=dev --no-audit --no-fund
FROM public.ecr.aws/docker/library/node:24-alpine
WORKDIR /app
ENV NODE_ENV=production
COPY --from=production /app/node_modules ./node_modules
COPY --from=build /app/dist ./dist
COPY --from=build /app/web/out ./web/out
COPY package.json 0*.sql 10_views.sql ./
COPY scripts/init-db.cjs scripts/rename-demo.sql ./scripts/
USER node
EXPOSE 3000
CMD ["node", "dist/main.js"]
