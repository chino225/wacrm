# syntax=docker/dockerfile:1
#
# WACRM — image de production.
#
# Node 20 est embarque dans l'image : l'hote peut rester en Node 18
# sans impact (Next 16 exige >= 20.9).
#
# NEXT_PUBLIC_* sont inlinees dans le bundle client AU BUILD, donc
# elles arrivent en ARG. Les secrets (service_role, ENCRYPTION_KEY,
# META_APP_SECRET) ne sont lus qu'au runtime : les passer en ARG les
# graverait dans l'historique de l'image, lisible par quiconque
# recupere celle-ci. Ils viennent de l'env du conteneur.
#
# Consequence a retenir : changer NEXT_PUBLIC_SITE_URL impose un
# rebuild, pas un simple redemarrage.

FROM node:20-alpine AS deps
WORKDIR /app
COPY package.json package-lock.json ./
RUN npm ci

FROM node:20-alpine AS builder
WORKDIR /app
COPY --from=deps /app/node_modules ./node_modules
COPY . .

ARG NEXT_PUBLIC_SUPABASE_URL
ARG NEXT_PUBLIC_SUPABASE_ANON_KEY
ARG NEXT_PUBLIC_SITE_URL
ARG NEXT_PUBLIC_APP_LOCALE=en
ENV NEXT_PUBLIC_SUPABASE_URL=$NEXT_PUBLIC_SUPABASE_URL \
    NEXT_PUBLIC_SUPABASE_ANON_KEY=$NEXT_PUBLIC_SUPABASE_ANON_KEY \
    NEXT_PUBLIC_SITE_URL=$NEXT_PUBLIC_SITE_URL \
    NEXT_PUBLIC_APP_LOCALE=$NEXT_PUBLIC_APP_LOCALE \
    NEXT_TELEMETRY_DISABLED=1

# Valeurs factices : certaines routes sont evaluees pendant le build et
# leur absence le fait echouer. Les vraies valeurs sont injectees au
# runtime et remplacent celles-ci.
ENV SUPABASE_SERVICE_ROLE_KEY=build-placeholder \
    ENCRYPTION_KEY=0000000000000000000000000000000000000000000000000000000000000000 \
    META_APP_SECRET=build-placeholder

RUN npm run build

FROM node:20-alpine AS runner
WORKDIR /app
ENV NODE_ENV=production \
    NEXT_TELEMETRY_DISABLED=1 \
    PORT=3000 \
    HOSTNAME=0.0.0.0

RUN addgroup -g 1001 -S nodejs && adduser -S nextjs -u 1001

COPY --from=builder /app/public ./public
COPY --from=builder --chown=nextjs:nodejs /app/.next/standalone ./
COPY --from=builder --chown=nextjs:nodejs /app/.next/static ./.next/static

USER nextjs
EXPOSE 3000
CMD ["node", "server.js"]
