"""Celery application configuration"""

import os
from celery import Celery

REDIS_URL = os.environ.get("REDIS_URL", "redis://localhost:6379/0")

app = Celery(
    "dcn_worker",
    broker=REDIS_URL,
    backend=REDIS_URL,
)

app.conf.update(
    task_serializer="json",
    accept_content=["json"],
    result_serializer="json",
    timezone="UTC",
    enable_utc=True,
    beat_schedule={
        "collect-system-stats": {
            "task": "tasks.collect_system_stats",
            "schedule": 3.0,
        },
        "cleanup-stale-connections": {
            "task": "tasks.cleanup_stale_connections",
            "schedule": 30.0,
        },
    },
)

from tasks import collect_system_stats, cleanup_stale_connections
