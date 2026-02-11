FROM python:3.9-slim
WORKDIR /app

# Copy requirements and install
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt

# Copy application code
COPY app.py .

# Add build timestamp to force rebuild
ARG BUILD_DATE
ENV BUILD_DATE=${BUILD_DATE}

EXPOSE 5000
CMD ["python", "app.py"]
