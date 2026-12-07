import os

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
DATABASE_PATH = os.path.join(BASE_DIR, "planner.db")

SECRET_KEY = "dev-key-change-me-later"

DEBUG = True
HOST = "0.0.0.0"
PORT = 5000

MAX_FOCUS_TASKS = 3
REVIEW_DAY = 5