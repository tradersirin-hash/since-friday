FROM python:3.13-alpine
WORKDIR /app
COPY server.py ./
COPY recorded ./recorded
USER nobody
EXPOSE 8080
HEALTHCHECK --interval=5s --timeout=3s --retries=10 CMD wget -qO- http://127.0.0.1:8080/health || exit 1
CMD ["python", "server.py"]
