#!/usr/bin/env python3
"""
Generate sample data for ClickHouse S3 PoC
This script creates CSV files with sample event and user activity data
"""

import csv
import random
import uuid
from datetime import datetime, timedelta
from pathlib import Path

# Configuration
NUM_EVENTS = 100000
NUM_USERS = 1000
NUM_ACTIVITIES = 50000
OUTPUT_DIR = Path(__file__).parent

# Sample data constants
EVENT_TYPES = ['page_view', 'click', 'purchase', 'signup', 'login', 'logout', 'search', 'add_to_cart']
ACTIVITY_TYPES = ['read', 'write', 'share', 'comment', 'like', 'download']

def generate_events():
    """Generate sample events data"""
    print(f"Generating {NUM_EVENTS} events...")

    output_file = OUTPUT_DIR / 'events.csv'
    with open(output_file, 'w', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['event_id', 'event_time', 'event_type', 'user_id', 'properties'])

        start_date = datetime.now() - timedelta(days=90)

        for i in range(NUM_EVENTS):
            event_id = str(uuid.uuid4())
            event_time = start_date + timedelta(
                seconds=random.randint(0, 90 * 24 * 3600)
            )
            event_type = random.choice(EVENT_TYPES)
            user_id = random.randint(1, NUM_USERS)
            properties = f'{{"value": {random.randint(1, 1000)}, "source": "web"}}'

            writer.writerow([
                event_id,
                event_time.strftime('%Y-%m-%d %H:%M:%S'),
                event_type,
                user_id,
                properties
            ])

            if (i + 1) % 10000 == 0:
                print(f"  Generated {i + 1} events...")

    print(f"Events data saved to {output_file}")

def generate_user_activities():
    """Generate sample user activities data"""
    print(f"Generating {NUM_ACTIVITIES} user activities...")

    output_file = OUTPUT_DIR / 'user_activities.csv'
    with open(output_file, 'w', newline='') as f:
        writer = csv.writer(f)
        writer.writerow(['activity_id', 'user_id', 'activity_date', 'activity_type',
                        'duration_seconds', 'metadata'])

        start_date = datetime.now() - timedelta(days=60)

        for i in range(NUM_ACTIVITIES):
            activity_id = str(uuid.uuid4())
            user_id = random.randint(1, NUM_USERS)
            activity_date = (start_date + timedelta(
                days=random.randint(0, 60)
            )).strftime('%Y-%m-%d')
            activity_type = random.choice(ACTIVITY_TYPES)
            duration_seconds = random.randint(1, 7200)
            metadata = f'{{"device": "mobile", "app_version": "1.{random.randint(0, 9)}.0"}}'

            writer.writerow([
                activity_id,
                user_id,
                activity_date,
                activity_type,
                duration_seconds,
                metadata
            ])

            if (i + 1) % 10000 == 0:
                print(f"  Generated {i + 1} activities...")

    print(f"User activities data saved to {output_file}")

def main():
    print("Starting data generation...")
    print(f"Output directory: {OUTPUT_DIR}")
    print()

    generate_events()
    print()
    generate_user_activities()
    print()
    print("Data generation complete!")
    print()
    print("Generated files:")
    print(f"  - {OUTPUT_DIR / 'events.csv'}")
    print(f"  - {OUTPUT_DIR / 'user_activities.csv'}")

if __name__ == '__main__':
    main()
