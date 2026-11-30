FROM python:3.13-alpine
WORKDIR /app
COPY servidor.py .
EXPOSE 8090
USER nobody
CMD ["python", "-u", "servidor.py"]
