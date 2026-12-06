# Standardised environment to run the factory end to end (replay mode needs no API key).
#   docker build -t task-factory .
#   docker run --rm -v "$PWD/out:/work/tasks" -v "$PWD/evidence:/work/evidence" task-factory
# Add `-e ANTHROPIC_API_KEY=... task-factory python -m taskfactory generate` for live LLM generation.
# For the official nop/oracle runs inside this container mount the Docker socket and use --docker.
FROM python:3.12-slim
RUN apt-get update && apt-get install -y --no-install-recommends git ca-certificates \
    && rm -rf /var/lib/apt/lists/*
WORKDIR /work
COPY pyproject.toml ./
RUN pip install --no-cache-dir "harbor==0.25.*" "pytest==9.0.2"
COPY . .
CMD ["python", "-m", "taskfactory", "generate", "--replay"]
