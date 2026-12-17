# Replace the UPPERCASE placeholders. The toolchain inside this file is the server's
# own; delivery only relies on the stage names and the runtime contract below.

# Build. Use the toolchain version pinned in server/.
FROM BUILD_IMAGE AS build
WORKDIR /src
COPY . .
# Writes the server executable to /out/my-app-server.
RUN BUILD_COMMAND

# Static checks and tests. CI builds this stage on its own with `--target check`,
# so it must not need a network service.
FROM build AS check
RUN CHECK_COMMAND

# Runtime: a minimal, non-root base image (for example a distroless one).
FROM RUNTIME_IMAGE
LABEL org.opencontainers.image.source="https://github.com/OWNER/my-app"
WORKDIR /app
COPY --from=build /out/my-app-server /app/my-app-server
# Non-secret config only. The environment is chosen at runtime, never at build time.
COPY config/ /app/config/
ENV PORT=8080
EXPOSE 8080
USER 65532:65532
ENTRYPOINT ["/app/my-app-server"]
