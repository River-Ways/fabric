FROM python:3.13-slim
ENV PYTHONDONTWRITEBYTECODE=1 PYTHONUNBUFFERED=1
WORKDIR /app
RUN useradd --system --uid 10001 --home-dir /nonexistent --shell /usr/sbin/nologin mailgw
COPY --chown=mailgw:mailgw server.py /app/server.py
RUN mkdir -p /var/lib/avenize-mail-gateway && chown -R mailgw:mailgw /var/lib/avenize-mail-gateway
USER 10001:10001
EXPOSE 8081
HEALTHCHECK --interval=30s --timeout=3s --start-period=10s --retries=3 CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:8081/healthz', timeout=2)"
CMD ["python", "/app/server.py"]
