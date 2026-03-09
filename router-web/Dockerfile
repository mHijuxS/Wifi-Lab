FROM python:3.11-slim

RUN pip install --no-cache-dir flask

WORKDIR /app
COPY app.py /app/app.py
COPY templates /app/templates

CMD ["python3", "/app/app.py"]
