# Base image: small official Python image
FROM python:3.12-slim

# Do not write .pyc files, print logs immediately
ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1

WORKDIR /app

# Install dependencies first (this layer is cached if requirements do not change)
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy the application code
COPY app.py .

# Run as a normal user, not root
RUN useradd --create-home appuser
USER appuser

EXPOSE 5000

# Docker checks this URL to know the container is healthy
HEALTHCHECK --interval=30s --timeout=3s \
  CMD python -c "import urllib.request; urllib.request.urlopen('http://127.0.0.1:5000/health')" || exit 1

# Production web server with 2 workers
CMD ["gunicorn", "--bind", "0.0.0.0:5000", "--workers", "2", "app:app"]
