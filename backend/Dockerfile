# Stoep backend image: build with Gradle, run on a plain JRE. Build context is backend/.
FROM eclipse-temurin:17-jdk AS build
WORKDIR /src
# Wrapper and build files first, so dependency downloads are cached until they change.
COPY gradlew settings.gradle.kts build.gradle.kts gradle.properties ./
COPY gradle gradle
RUN ./gradlew --no-daemon dependencies > /dev/null
COPY src src
RUN ./gradlew --no-daemon installDist -x test

FROM eclipse-temurin:17-jre
RUN apt-get update && apt-get install -y --no-install-recommends curl && rm -rf /var/lib/apt/lists/* \
    && useradd --system --uid 10001 stoep
COPY --from=build /src/build/install/stoep-backend /app
USER stoep
WORKDIR /app
# The host sets PORT (Render: 10000); the server listens on it, 8080 otherwise.
ENV PORT=8080 JAVA_TOOL_OPTIONS="-XX:MaxRAMPercentage=75"
EXPOSE 8080
HEALTHCHECK --interval=30s --timeout=5s --start-period=40s --retries=3 \
    CMD curl -fsS "http://localhost:${PORT}/health" || exit 1
ENTRYPOINT ["/app/bin/stoep-backend"]
