# The end-to-end suite as an image. Replace the UPPERCASE placeholders.
# Contract: it tests the app at $BASE_URL, exits non-zero when a test fails,
# and writes failure artifacts (traces, screenshots) to $RESULTS_DIR.
# If the suite drives a browser, TEST_IMAGE must include it.
FROM TEST_IMAGE
WORKDIR /e2e
COPY . .
RUN INSTALL_COMMAND
ENV BASE_URL=http://localhost:8150
ENV RESULTS_DIR=/results
ENTRYPOINT ["RUN_COMMAND"]
