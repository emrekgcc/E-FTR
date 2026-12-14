import json
import re
from functools import lru_cache
from pathlib import Path
from urllib.parse import parse_qs, urlparse

from fastapi import HTTPException
from . import models as m


def youtube_url(value):
    if not value:
        return ''
    parsed = urlparse(value)
    if parsed.scheme != 'https' or parsed.username or parsed.password or parsed.port or parsed.hostname not in {'youtube.com', 'www.youtube.com', 'm.youtube.com', 'youtu.be'}:
        raise ValueError('Geçerli bir HTTPS YouTube video bağlantısı girin.')
    if parsed.hostname == 'youtu.be':
        identifier = parsed.path.lstrip('/')
    elif parsed.path == '/watch':
        identifier = parse_qs(parsed.query).get('v', [''])[0]
    elif parsed.path.startswith(('/embed/', '/shorts/')):
        identifier = parsed.path.split('/')[-1]
    else:
        identifier = ''
    if not re.fullmatch(r'[A-Za-z0-9_-]{11}', identifier):
        raise ValueError('Video kimliği içeren bir YouTube bağlantısı girin.')
    return 'https://www.youtube.com/watch?v=' + identifier


@lru_cache(maxsize=1)
def builtin_exercises():
    entries = json.loads((Path(__file__).parent / 'data/exercises.json').read_text(encoding='utf-8'))
    return {entry['id']: entry for entry in entries}


def exercise_reference(db, clinic_id, identifier):
    builtin = builtin_exercises().get(identifier)
    if builtin:
        return builtin
    exercise = db.get(m.Exercise, identifier)
    if exercise is None or exercise.clinic_id not in (None, clinic_id):
        raise HTTPException(422, 'Hareket bu kliniğin kütüphanesinde bulunamadı.')
    resource = db.get(m.ExerciseResource, identifier)
    return {'id': exercise.id, 'name': exercise.name, 'description': exercise.description,
            'video_url': resource.video_url if resource else '', 'diagram_key': None, 'source_url': ''}
