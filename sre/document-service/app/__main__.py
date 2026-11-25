"""Entrypoint: ``python -m app``."""

import uvicorn

from app.config import Settings
from app.logging_config import configure_logging
from app.main import create_app


def main() -> None:
    settings = Settings.from_env()
    configure_logging(settings.log_level)
    # log_config=None sends uvicorn's own logs through our JSON handler;
    # access_log=False because the request middleware already logs each request.
    uvicorn.run(create_app(settings), host="0.0.0.0", port=settings.port, log_config=None, access_log=False)


if __name__ == "__main__":
    main()
