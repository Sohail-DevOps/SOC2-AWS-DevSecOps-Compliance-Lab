FROM python:3.12-slim

WORKDIR /app

COPY requirements.txt .

RUN pip install --no-cache-dir -r requirements.txt \
    && useradd --create-home appuser

COPY app/ ./app/

RUN chown -R appuser:appuser /app

USER appuser

EXPOSE 5000

RUN useradd --no-create-home appuser

USER appuser

CMD ["gunicorn", "--bind", "0.0.0.0:5000", "app.app:app"]
