# Replace the UPPERCASE placeholders. The toolchain inside this file is the client's
# own; delivery only relies on the stage names and the output contract below.

# Build. Use the toolchain version pinned in client/.
FROM BUILD_IMAGE AS build
WORKDIR /src
COPY . .
# Writes the static site to /out: index.html at the root, every other file
# referenced by a relative URL (./...), so it loads from any base.
RUN BUILD_COMMAND

# Lint and tests. CI builds this stage on its own with `--target check`. If the
# tests drive a browser, BUILD_IMAGE must include it.
FROM build AS check
RUN CHECK_COMMAND

# Output only: CI and pod_up.sh export this stage's files to client/dist.
# No image is published for the client.
FROM scratch
COPY --from=build /out/ /
