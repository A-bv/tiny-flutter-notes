# Server contract

Set `--dart-define=API_URL=https://your-server` to point the app at your own
server. Each note is JSON:

```json
{ "id": "string", "text": "string", "createdAt": "ISO-8601 string" }
```

The app uses three routes:

- `GET /notes` returns every note.
- `POST /notes` stores one note and returns it.
- `DELETE /notes/{id}` removes one note. A `404` is treated as already
  removed.
