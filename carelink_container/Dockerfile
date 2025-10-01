FROM python:3.11-slim

# System deps
RUN apt-get update && apt-get install -y --no-install-recommends git bash curl \
 && rm -rf /var/lib/apt/lists/*

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Get the code
RUN git clone https://github.com/ondrej1024/carelink-python-client.git /app

# Install Python deps
RUN pip install --no-cache-dir -r requirements.txt

EXPOSE 8081

# 👇 No CMD/ENTRYPOINT here on purpose
