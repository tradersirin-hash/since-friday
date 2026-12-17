# Supply Chain Orchestrator Community. The digest is the multi-platform index of this tag; the amd64
# image behind it is sha256:6ff41ba17da63807b29f680dda4e1141ec0862ccd3ba14bde7c702115693906a.
FROM containers.intersystems.com/intersystems/supplychainorchestrator-community:2026.1-1.7.3@sha256:b3f81d4a530251b9ed937125599b5f9c1fbde8f9b965b1a9f2098ec1febf6197

USER root
RUN mkdir -p /opt/sincefriday && chown irisowner:irisowner /opt/sincefriday
USER irisowner
WORKDIR /opt/sincefriday

# The contest data: from the official template at a fixed commit, checked against its SHA-256.
COPY --chown=irisowner:irisowner tools/fetch_dataset.py tools/
COPY --chown=irisowner:irisowner data/contest-dataset.sha256 data/
COPY --chown=irisowner:irisowner data/contest-dataset.sha256 datase[t]/* dataset/
RUN python3 tools/fetch_dataset.py dataset

COPY --chown=irisowner:irisowner docker/ docker/
COPY --chown=irisowner:irisowner weather/ weather/
COPY --chown=irisowner:irisowner data/ data/
COPY --chown=irisowner:irisowner ubl/ ubl/
COPY --chown=irisowner:irisowner src/ src/
COPY --chown=irisowner:irisowner tests/ tests/
RUN bash docker/install.sh
COPY --chown=irisowner:irisowner web/ web/

HEALTHCHECK --interval=5s --timeout=5s --start-period=180s --retries=12 CMD ["python3", "/opt/sincefriday/docker/healthcheck.py"]
CMD ["--after", "bash /opt/sincefriday/docker/start.sh"]
