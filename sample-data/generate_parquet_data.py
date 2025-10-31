#!/usr/bin/env python3
"""
Generate sample data in Parquet format for ClickHouse S3 Data Lake PoC
Creates partitioned parquet files in data lake style structure
"""

import random
import uuid
from datetime import datetime, timedelta
from pathlib import Path
import pandas as pd
import pyarrow as pa
import pyarrow.parquet as pq

# Configuration
NUM_EVENTS = 100000
NUM_USERS = 1000
OUTPUT_DIR = Path(__file__).parent / 'datalake'

# Sample data constants
EVENT_TYPES = ['page_view', 'click', 'purchase', 'signup', 'login', 'logout', 'search', 'add_to_cart']
ACTIVITY_TYPES = ['read', 'write', 'share', 'comment', 'like', 'download']

def ensure_dir(path):
    """Create directory if it doesn't exist"""
    path.mkdir(parents=True, exist_ok=True)

def generate_events_parquet():
    """Generate sample events data in partitioned parquet format"""
    print(f"Generating {NUM_EVENTS} events in parquet format...")

    # Generate all events
    events = []
    start_date = datetime.now() - timedelta(days=90)

    for i in range(NUM_EVENTS):
        event_time = start_date + timedelta(seconds=random.randint(0, 90 * 24 * 3600))
        events.append({
            'event_id': str(uuid.uuid4()),
            'event_time': event_time,
            'event_type': random.choice(EVENT_TYPES),
            'user_id': random.randint(1, NUM_USERS),
            'value': random.randint(1, 1000),
            'source': random.choice(['web', 'mobile', 'api']),
            'year': event_time.year,
            'month': event_time.month,
            'day': event_time.day
        })

        if (i + 1) % 10000 == 0:
            print(f"  Generated {i + 1} events...")

    # Convert to DataFrame
    df = pd.DataFrame(events)

    # Write partitioned by year/month/day
    print("Writing partitioned parquet files...")

    base_path = OUTPUT_DIR / 'events'
    ensure_dir(base_path)

    # Group by partition columns and write
    partition_count = 0
    for (year, month, day), group in df.groupby(['year', 'month', 'day']):
        partition_path = base_path / f'year={year}' / f'month={month:02d}' / f'day={day:02d}'
        ensure_dir(partition_path)

        # Drop partition columns from data (they're in the path)
        data_to_write = group.drop(['year', 'month', 'day'], axis=1)

        # Write parquet file
        output_file = partition_path / f'events_{year}{month:02d}{day:02d}.parquet'
        data_to_write.to_parquet(output_file, engine='pyarrow', index=False)
        partition_count += 1

        print(f"  Wrote partition year={year}/month={month:02d}/day={day:02d} ({len(group)} records)")

    print(f"Events data saved to {base_path} ({partition_count} partitions)")
    return df

def generate_user_activities_parquet():
    """Generate sample user activities in partitioned parquet format"""
    print(f"\nGenerating user activities in parquet format...")

    activities = []
    start_date = datetime.now() - timedelta(days=60)

    for i in range(NUM_EVENTS // 2):  # 50k activities
        activity_time = start_date + timedelta(days=random.randint(0, 60))
        activities.append({
            'activity_id': str(uuid.uuid4()),
            'user_id': random.randint(1, NUM_USERS),
            'activity_date': activity_time.date(),
            'activity_type': random.choice(ACTIVITY_TYPES),
            'duration_seconds': random.randint(1, 7200),
            'device': random.choice(['mobile', 'desktop', 'tablet']),
            'app_version': f"1.{random.randint(0, 9)}.0",
            'year': activity_time.year,
            'month': activity_time.month
        })

        if (i + 1) % 10000 == 0:
            print(f"  Generated {i + 1} activities...")

    df = pd.DataFrame(activities)

    # Write partitioned by year/month
    print("Writing partitioned parquet files...")

    base_path = OUTPUT_DIR / 'user_activities'
    ensure_dir(base_path)

    partition_count = 0
    for (year, month), group in df.groupby(['year', 'month']):
        partition_path = base_path / f'year={year}' / f'month={month:02d}'
        ensure_dir(partition_path)

        data_to_write = group.drop(['year', 'month'], axis=1)

        output_file = partition_path / f'activities_{year}{month:02d}.parquet'
        data_to_write.to_parquet(output_file, engine='pyarrow', index=False)
        partition_count += 1

        print(f"  Wrote partition year={year}/month={month:02d} ({len(group)} records)")

    print(f"User activities saved to {base_path} ({partition_count} partitions)")
    return df

def generate_summary_stats():
    """Generate summary statistics file (non-partitioned)"""
    print("\nGenerating summary statistics...")

    stats = []
    for user_id in range(1, min(NUM_USERS, 100) + 1):
        stats.append({
            'user_id': user_id,
            'total_events': random.randint(50, 500),
            'total_activities': random.randint(20, 200),
            'avg_session_duration': random.uniform(60, 3600),
            'last_active': datetime.now() - timedelta(days=random.randint(0, 30)),
            'status': random.choice(['active', 'inactive', 'trial'])
        })

    df = pd.DataFrame(stats)

    base_path = OUTPUT_DIR / 'user_stats'
    ensure_dir(base_path)

    output_file = base_path / 'user_stats.parquet'
    df.to_parquet(output_file, engine='pyarrow', index=False)

    print(f"User stats saved to {output_file} ({len(stats)} records)")
    return df

def print_structure():
    """Print the generated data lake structure"""
    print("\n" + "="*60)
    print("Data Lake Structure Created:")
    print("="*60)

    def print_tree(directory, prefix="", max_depth=4, current_depth=0):
        if current_depth >= max_depth:
            return

        try:
            contents = sorted(directory.iterdir(), key=lambda x: (not x.is_dir(), x.name))
            for i, path in enumerate(contents):
                is_last = i == len(contents) - 1
                current_prefix = "└── " if is_last else "├── "
                print(f"{prefix}{current_prefix}{path.name}")

                if path.is_dir() and current_depth < max_depth - 1:
                    extension = "    " if is_last else "│   "
                    print_tree(path, prefix + extension, max_depth, current_depth + 1)
        except PermissionError:
            pass

    print_tree(OUTPUT_DIR)
    print("="*60)

def main():
    print("="*60)
    print("Data Lake Parquet Generator")
    print("="*60)
    print(f"Output directory: {OUTPUT_DIR}")
    print()

    # Generate data
    events_df = generate_events_parquet()
    activities_df = generate_user_activities_parquet()
    stats_df = generate_summary_stats()

    # Print summary
    print("\n" + "="*60)
    print("Generation Complete!")
    print("="*60)
    print(f"Total events: {len(events_df)}")
    print(f"Total activities: {len(activities_df)}")
    print(f"Total stats: {len(stats_df)}")
    print()

    # Print directory structure
    print_structure()

    print("\nNext steps:")
    print("1. Upload to MinIO: docker cp sample-data/datalake/ minio:/data/")
    print("2. Run init-scripts/02-create-datalake-tables.sql")
    print("3. Query the data lake!")

if __name__ == '__main__':
    try:
        import pandas as pd
        import pyarrow as pa
        import pyarrow.parquet as pq
    except ImportError:
        print("ERROR: Required packages not installed!")
        print("Please run: pip install pandas pyarrow")
        exit(1)

    main()
