FROM scratch
ARG TARGETARCH
COPY dist/ /release/
COPY image-bin/pods-${TARGETARCH} /pods
ENTRYPOINT ["/pods"]
