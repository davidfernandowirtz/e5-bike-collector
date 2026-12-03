import os
from dotenv import load_dotenv

load_dotenv()

GBFS_URL = os.getenv('GBFS_URL')
DATABASE_URL = os.getenv('DATABASE_URL')
EVERY_SECONDS = int(os.getenv('EVERY_SECONDS'))