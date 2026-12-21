import gzip
import hashlib
import json
import sqlite3
import time
from contextlib import closing, contextmanager


TABLES = (
    'libraries', 'comics', 'comic_meta', 'comic_reading_histories',
    'tags', 'comic_tags', 'authors', 'comic_authors', 'image_sets',
    'image_set_images',
)
SETTINGS = {
    'version': 3, 'themePreference': 'dark', 'localePreference': 'en',
    'autoUpdate': False, 'readerAutoPlayIntervalSeconds': 17,
    'autoPlayMode': 'seriesLoop', 'readingMode': 'doublePage',
}


def require(condition, message):
    if not condition:
        raise RuntimeError(message)


def read_json(path):
    return json.loads(path.read_text(encoding='utf-8-sig'))


def write_json(path, value):
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False), encoding='utf-8')


@contextmanager
def connect(support):
    path = support / 'my_database.sqlite'
    require(path.is_file(), 'Expected database missing: ' + str(path))
    with closing(sqlite3.connect(path)) as database:
        with database:
            yield database


def seed(support, media, fixture, preferences_io=None):
    book = media / 'comics/Upgrade Sentinel'
    album = media / 'images/Album Sentinel'
    book.mkdir(parents=True)
    album.mkdir(parents=True)
    raw = fixture.read_bytes()
    for page in range(1, 4):
        (book / f'{page:03}.png').write_bytes(raw)
    (album / 'image.png').write_bytes(raw)
    now = int(time.time() * 1000)
    with connect(support) as database:
        database.execute('PRAGMA foreign_keys=ON')
        for identity, catalog, location in [
            ('upgrade-comics', 'comic', book.parent),
            ('upgrade-images', 'image_set', album.parent),
        ]:
            database.execute(
                'INSERT INTO libraries(library_id,kind,catalog_kind,root_path,name,'
                'enabled_format_groups,created_at,scan_on_startup,scan_interval) '
                'VALUES(?,?,?,?,?,?,?,?,?)',
                (identity, 'local', catalog, str(location), identity, '[]', now, 0, 'disabled'),
            )
        database.execute(
            'INSERT INTO comics(comic_id,path,resource_type,resource_size,created_at,'
            'last_updated_at,library_id) VALUES(?,?,?,?,?,?,?)',
            ('upgrade-comic', str(book), 'dir', len(raw) * 3, now, now, 'upgrade-comics'),
        )
        database.execute(
            'INSERT INTO comic_meta(comic_id,title,page_count,description,published_at,'
            'title_locked,tags_locked,languages) VALUES(?,?,?,?,?,?,?,?)',
            ('upgrade-comic', 'Upgrade Sentinel Comic', 3, 'Preserve across rename',
             1718409600000, 1, 1, '["ja"]'),
        )
        database.execute(
            'INSERT INTO comic_reading_histories(comic_id,title,last_read_time,page_index) '
            'VALUES(?,?,?,?)', ('upgrade-comic', 'Upgrade Sentinel Comic', now, 1),
        )
        database.execute('INSERT INTO tags(name) VALUES(?)', ('upgrade-sentinel-tag',))
        database.execute('INSERT INTO comic_tags(comic_id,tag_name) VALUES(?,?)',
                         ('upgrade-comic', 'upgrade-sentinel-tag'))
        database.execute('INSERT INTO authors(id,name) VALUES(?,?)',
                         (900001, 'Upgrade Sentinel Author'))
        database.execute('INSERT INTO comic_authors(comic_id,author_id) VALUES(?,?)',
                         ('upgrade-comic', 900001))
        database.execute(
            'INSERT INTO image_sets(image_set_id,library_id,relative_path,name,created_at) '
            'VALUES(?,?,?,?,?)',
            ('upgrade-album', 'upgrade-images', 'Album Sentinel', 'Upgrade Sentinel Album', now),
        )
        database.execute(
            'INSERT INTO image_set_images(image_set_image_id,library_id,image_set_id,'
            'carrier_relative_path,member_path,carrier_kind,name,sort_order,width,height) '
            'VALUES(?,?,?,?,?,?,?,?,?,?)',
            ('upgrade-image', 'upgrade-images', 'upgrade-album', 'Album Sentinel/image.png',
             '', 'file', 'image.png', 7, 100, 150),
        )
    preferences_path = support / 'shared_preferences.json'
    preferences = (preferences_io.read() if preferences_io else
                   read_json(preferences_path) if preferences_path.exists() else {})
    preferences.update({
        'flutter.app_setting_json': json.dumps(SETTINGS),
        'flutter.metadata_last_auto_backup_at_v1': 0,
        'flutter.library_sort_comics': 'title,true',
        'flutter.upgrade_acceptance_sentinel': 'must-survive',
    })
    if preferences_io:
        preferences_io.write(preferences)
    else:
        write_json(preferences_path, preferences)


def snapshot(support, preferences_io=None):
    with connect(support) as database:
        require(database.execute('PRAGMA integrity_check').fetchone()[0] == 'ok',
                'Database integrity check failed')
        require(not database.execute('PRAGMA foreign_key_check').fetchall(),
                'Database foreign key check failed')
        tables = {}
        for table in TABLES:
            cursor = database.execute('SELECT * FROM ' + table + ' ORDER BY 1')
            tables[table] = {
                'columns': [column[0] for column in cursor.description],
                'rows': [list(row) for row in cursor.fetchall()],
            }
    backups = {}
    for path in (support / 'metadata_backups').glob('*.hlmeta.json.gz'):
        raw = path.read_bytes()
        decoded = gzip.decompress(raw).decode('utf-8')
        json.loads(decoded)
        backups[path.name] = {
            'sha256': hashlib.sha256(raw).hexdigest(),
            'containsSeededComic': 'Upgrade Sentinel Comic' in decoded,
        }
    return {
        'tables': tables, 'preferences': (preferences_io.read() if preferences_io else
                                        read_json(support / 'shared_preferences.json')),
        'backups': backups,
    }


def differences(before, after, migrated):
    failures = []
    for table, expected in before['tables'].items():
        actual = after['tables'][table]
        if not set(expected['columns']).issubset(actual['columns']):
            failures.append(table + ': original columns missing')
            continue
        indices = [actual['columns'].index(column) for column in expected['columns']]
        rows = [[row[index] for index in indices] for row in actual['rows']]
        if rows != expected['rows']:
            failures.append(table + ': original records changed')
    for name, expected in before['backups'].items():
        if after['backups'].get(name) != expected:
            failures.append('Original backup changed or missing: ' + name)
    old_preferences = before['preferences']
    preferences = after['preferences']
    old_settings = json.loads(old_preferences['flutter.app_setting_json'])
    settings = json.loads(preferences.get('flutter.app_setting_json', '{}'))
    for name, expected in old_settings.items():
        if name != 'version' and settings.get(name) != expected:
            failures.append('Setting changed: ' + name)
    if preferences.get('flutter.upgrade_acceptance_sentinel') != 'must-survive':
        failures.append('Preference sentinel lost')
    sort_key = ('flutter.library.upgrade-comics.library_sort_comics'
                if migrated else 'flutter.library_sort_comics')
    if preferences.get(sort_key) != 'title,true':
        failures.append('Sort preference not preserved at ' + sort_key)
    return failures
