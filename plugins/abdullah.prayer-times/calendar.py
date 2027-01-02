import argparse
import hashlib
import json
import math
import urllib.parse
import urllib.request
from datetime import datetime
from pathlib import Path
from zoneinfo import ZoneInfo

CONFIG = Path.home() / '.config/omarchy/prayer-location.json'
CACHE = Path.home() / '.cache/omarchy-prayer-times'


def read_json(path, fallback):
    try:
        return json.loads(path.read_text())
    except (OSError, ValueError):
        return fallback


def save(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_suffix('.tmp')
    temporary.write_text(json.dumps(data))
    temporary.chmod(0o600)
    temporary.replace(path)


def request(url):
    with urllib.request.urlopen(url, timeout=20) as response:
        body = response.read(2 * 1024 * 1024 + 1)
    if len(body) > 2 * 1024 * 1024:
        raise ValueError('Timetable response too large')
    return json.loads(body)


def validate(data):
    if not isinstance(data, list) or not 28 <= len(data) <= 31:
        raise ValueError('Invalid monthly timetable')
    for day in data:
        for prayer in ['Fajr', 'Sunrise', 'Dhuhr', 'Asr', 'Maghrib', 'Isha']:
            value = str(day['timings'][prayer]).split(' ')[0]
            hour, minute = map(int, value.split(':'))
            if not 0 <= hour <= 23 or not 0 <= minute <= 59:
                raise ValueError('Invalid prayer time')
    ZoneInfo(data[0]['meta']['timezone'])
    return data


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--refresh', action='store_true')
    parser.add_argument('--detect', action='store_true')
    parser.add_argument('--city')
    parser.add_argument('--country')
    parser.add_argument('--latitude', type=float)
    parser.add_argument('--longitude', type=float)
    parser.add_argument('--zone')
    args = parser.parse_args()
    location = read_json(CONFIG, {})
    if not isinstance(location, dict):
        location = {}
    try:
        ZoneInfo(location.get('zone', 'Asia/Karachi'))
    except (ValueError, KeyError):
        location = {}
    previous = location
    error = ''
    try:
        if args.city is not None:
            city = args.city.strip()
            country = (args.country or '').strip()
            if not city or len(city) > 120 or len(country) > 120:
                raise ValueError('Enter a valid city name')
            has_coords = args.latitude is not None or args.longitude is not None
            if has_coords:
                if (args.latitude is None or args.longitude is None
                        or not math.isfinite(args.latitude) or not math.isfinite(args.longitude)
                        or not -90.0 <= args.latitude <= 90.0
                        or not -180.0 <= args.longitude <= 180.0):
                    raise ValueError('Invalid coordinates')
                location = {'city': city, 'country': country, 'latitude': args.latitude, 'longitude': args.longitude}
                if args.zone:
                    zone_name = args.zone.strip()
                    ZoneInfo(zone_name)
                    location['zone'] = zone_name
            else:
                if not country:
                    raise ValueError('Enter a city and country (e.g. Lahore, Pakistan)')
                location = {'city': city, 'country': country}
        elif args.detect or not location:
            result = request('https://ipwho.is/?fields=success,city,country,latitude,longitude,timezone')
            if result.get('success') is not True or not result.get('city'):
                raise ValueError('Location detection unavailable')
            location = {key: result[key] for key in ['city', 'country', 'latitude', 'longitude']}
            location['zone'] = result.get('timezone', {}).get('id', 'Asia/Karachi')
        zone = ZoneInfo(location.get('zone', 'Asia/Karachi'))
        now = datetime.now(zone)
        key = hashlib.sha256(json.dumps(location, sort_keys=True).encode()).hexdigest()[:16]
        cache_path = CACHE / f'{key}-{now.year}-{now.month}.json'
        cached = read_json(cache_path, {})
        if args.refresh or args.detect or args.city is not None or not cached:
            params = {'method': 1, 'school': 1, 'city': location['city'], 'country': location['country']}
            endpoint = 'calendarByCity'
            if 'latitude' in location and 'longitude' in location:
                endpoint = 'calendar'
                params = {'method': 1, 'school': 1, 'latitude': location['latitude'], 'longitude': location['longitude']}
            response = request(f'https://api.aladhan.com/v1/{endpoint}/{now.year}/{now.month}?' + urllib.parse.urlencode(params))
            if response.get('code') != 200:
                raise ValueError('Timetable service unavailable')
            days = validate(response['data'])
            location['zone'] = days[0]['meta']['timezone']
            final_key = hashlib.sha256(json.dumps(location, sort_keys=True).encode()).hexdigest()[:16]
            cached = {'days': days, 'updatedAt': datetime.now().astimezone().isoformat()}
            save(CACHE / f'{final_key}-{now.year}-{now.month}.json', cached)
            save(CONFIG, location)
        days = validate(cached['days'])
    except Exception as exc:
        error = str(exc) if isinstance(exc, ValueError) else 'Offline or service unavailable'
        location = previous
        zone = ZoneInfo(location.get('zone', 'Asia/Karachi'))
        now = datetime.now(zone)
        key = hashlib.sha256(json.dumps(location, sort_keys=True).encode()).hexdigest()[:16]
        cached = read_json(CACHE / f'{key}-{now.year}-{now.month}.json', {})
        try:
            days = validate(cached['days'])
        except (KeyError, TypeError, ValueError):
            days = []
        error += ' · showing saved times' if days else ' · no saved timetable for this month'
    zone = ZoneInfo(location.get('zone', 'Asia/Karachi'))
    offset = datetime.now(zone).utcoffset().total_seconds()
    print(json.dumps({'city': ', '.join(filter(None, [location.get('city'), location.get('country')])),
                      'savedCity': location.get('city', ''), 'savedCountry': location.get('country', ''),
                      'days': days, 'offset': offset, 'updatedAt': cached.get('updatedAt', ''), 'error': error}))


if __name__ == '__main__':
    main()
