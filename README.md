# pgraft: gear-репозиторий для ALT Linux p11 (AfLinux)

pgraft (github.com/pgElephant/pgraft): расширение PostgreSQL с консенсусом
Raft (etcd-io/raft, на Go) для выбора лидера и защиты от split-brain;
работает вместе с pgbalancer.
Из одного репозитория собираются пакеты под четыре сервера PostgreSQL:

| Вариант (`.gear/variants`) | Пакет | Сервер |
|---|---|---|
| `postgresql17` | `postgresql17-pgraft` | PostgreSQL 17 из p11 |
| `postgresql18` | `postgresql18-pgraft` | PostgreSQL 18 из p11 |
| `postgresql18-1C` | `postgresql18-1C-pgraft` | PostgreSQL 18 для 1С из p11 (postgresql18-1C) |
| `postgrespro-1c-18` | `postgrespro-1c-18-pgraft` | Postgres Pro 1C 18 (repo.postgrespro.ru) |

## Что внутри

| Путь | Что это |
|---|---|
| `pgraft.spec` | spec; `@pgver@` подставляет gear (specsubst) из тега варианта |
| `pgraft/` | исходники апстрима (ветка `upstream`, тег `v<версия>`) с нашими правками в `main` (идут в патч) |
| `.gear/rules` | tar из тега `v@version@`, патч между ним и `main`, specsubst `pgver` |
| `.gear/variants` | варианты сборки для `build-gear.sh` |
| `.gear/tags/list` | сохранённые теги апстрима (`gear-store-tags`) |
| `update-sources.sh` | обновление из апстрима (`-c`: ещё коммит, сборка и выкладка) |
| `pgpro_repo.sh` | подключает репозиторий Postgres Pro 1C 18 на целевой системе (запуск от root) |

Наши правки апстрима (в патче): каталог `pgraft/src/vendor` (зависимости Go,
`go mod vendor`), чтобы hasher собирал без сети. В spec: Go из системного
`golang` (`GOTOOLCHAIN=local`, `GOFLAGS=-mod=vendor`, `GOPROXY=off`), пакет
владеет только файлами pgraft в каталогах сервера.

## Сборка и выкладка

```bash
~/claude-desktop/git/RPM/build-gear.sh pgraft
VARIANTS="postgresql18" ~/claude-desktop/git/RPM/build-gear.sh pgraft   # только один вариант
```

Для каждого варианта `build-gear.sh` ставит на HEAD тег
`<вариант>-<Version>-<Release>` (`gear-create-tag -s pgver=...`), собирает
его в hasher `~/hasher_p11` и кладёт rpm в
`~/claude-desktop/repo/x86_64/RPMS.aflinux`, src.rpm в
`~/claude-desktop/repo/srpm`. Вариант Postgres Pro собирается с
`~/apt/apt.conf.p11-pgpro.x86_64` (p11 + repo.postgrespro.ru/1c/1c-18). Если
тег варианта уже стоит на другом коммите, поднимите `Release`.

Вручную один вариант:

```bash
cd ~/claude-desktop/git/RPM/pgraft
gear-create-tag -n postgresql18-1.0.0-alt2 -s pgver=postgresql18
gear -t postgresql18-1.0.0-alt2 --hasher -- hsh --apt-config=$HOME/apt/apt.conf.p11.x86_64 --no-sisyphus-check ~/hasher_p11
```

## Обновление

Версии: `Version` = версия апстрима, `Release: alt<N>`; новая версия
апстрима: N = 1, правка только spec или патча: N+1 и запись в `%changelog`.

### Скриптом

```bash
cd ~/claude-desktop/git/RPM/pgraft
./update-sources.sh            # самый новый тег v* апстрима
./update-sources.sh -r v2.0    # конкретный тег (или ветка)
./update-sources.sh -c         # то же + gear-commit, сборка всех вариантов и выкладка
```

### Вручную

1. `git switch upstream`, заменить `pgraft/` деревом нового тега
   апстрима (без `.git`), `git commit`, `git tag v<версия>`.
2. `git switch main && git merge upstream`, разрешить конфликты с нашими
   правками, `gear-store-tags -ac`.
2а. При конфликте в `pgraft/src/go.mod` взять версию апстрима (`git checkout --theirs pgraft/src/go.mod`). `cd pgraft/src && rm -rf vendor && GOTOOLCHAIN=local go mod tidy && GOTOOLCHAIN=local go mod vendor`, коммит.
3. В spec `Version`, `Release: alt1`, `add_changelog -e "- <версия>" pgraft.spec`.
4. `gear-commit`, `../build-gear.sh pgraft`.

Новый сервер PostgreSQL (например postgresql19): строка в `.gear/variants`,
для Postgres Pro ещё apt.conf с его репозиторием в `~/apt`.

## Что встроено и почему

- `pgraft/src/vendor`: модули Go (go.etcd.io/raft и зависимости). В p11 нет
  пакетов golang-модулей для сборки, а hasher работает без сети, поэтому
  они в репозитории; обновляются `update-sources.sh` (go mod vendor).
- json-c и libpq: системные.

