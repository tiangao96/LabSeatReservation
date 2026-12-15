# ---------------------------------------------------------------------------
# Multi-stage build: stage 1 packages with Maven, stage 2 keeps only a JRE plus the executable jar.
#
#   docker build -t lab-reservation-system:1.0.0 .
#
# Build artifact: /app/app.jar (a Spring Boot executable jar with all dependencies bundled)
# Runtime environment variables are documented in docker-compose.yml and README.
# ---------------------------------------------------------------------------

# ---------- stage 1: build ----------
FROM maven:3.9-eclipse-temurin-17 AS build
WORKDIR /build

# Copy only the pom first to warm the dependency cache via Docker layer caching; dependencies are re-fetched only when the pom changes
COPY pom.xml .
RUN mvn -B -q dependency:go-offline || true

# Then copy the sources and package for real
COPY src ./src
RUN mvn -B -q clean package -DskipTests \
    && cp target/lab-server-*.jar /build/app.jar

# ---------- stage 2: runtime ----------
FROM eclipse-temurin:17-jre
WORKDIR /app

# wget is used by the healthcheck
RUN apt-get update \
    && apt-get install -y --no-install-recommends wget \
    && rm -rf /var/lib/apt/lists/*

COPY --from=build /build/app.jar /app/app.jar

# On-disk directory for uploaded files such as avatars (matches app.storage.upload-dir in application.yml)
RUN mkdir -p /app/uploads

EXPOSE 8080

# Entrypoint: pass SERVER_PORT through to Spring (consistent with deploy/lab-deploy.sh)
ENTRYPOINT ["sh", "-c", "exec java -Dfile.encoding=UTF-8 -jar /app/app.jar --spring.profiles.active=${SPRING_PROFILES_ACTIVE:-prod} --server.port=${SERVER_PORT:-8080}"]
