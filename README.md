# pgraft: gear-репозиторий для ALT Linux p11 (AltLinux)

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

## Описание программы

### Что это и для чего

pgraft это расширение PostgreSQL. Серверы кластера голосованием по алгоритму Raft
выбирают одного лидера, и двух лидеров одновременно быть не может. Ещё есть
небольшое хранилище «ключ и значение», одинаковое на всех узлах.

Чего расширение **не** делает: не копирует данные баз и само не повышает реплику
до ведущего сервера. Репликацию и переключение настраивают отдельно, а pgraft
отвечает на вопрос «кто сейчас главный».

### Установка

От root, на каждом узле, под свою версию PostgreSQL:

```bash
apt-get update && apt-get install postgresql18-pgraft
```

Узлов должно быть нечётное число, минимум три: из трёх можно потерять один.

### Настройка

Каталог состояния вне каталога PostgreSQL (от root):

```bash
install -d -o postgres -g postgres -m 0700 /var/lib/pgraft
```

В `postgresql.conf` на каждом узле:

```ini
shared_preload_libraries = 'pgraft'
pgraft.name = 'node1'
pgraft.initial_cluster = 'node1=http://АДРЕС1:7001,node2=http://АДРЕС2:7001,node3=http://АДРЕС3:7001'
pgraft.initial_cluster_state = 'new'
pgraft.initial_cluster_token = 'pgraft-cluster-1'
pgraft.listen_peer_urls = 'http://АДРЕС1:7001'
pgraft.initial_advertise_peer_urls = 'http://АДРЕС1:7001'
pgraft.data_dir = '/var/lib/pgraft'
```

| Параметр | На разных узлах |
|---|---|
| `pgraft.name`, `listen_peer_urls`, `initial_advertise_peer_urls` | свои |
| `pgraft.initial_cluster`, `initial_cluster_token` | одинаковые |
| `pgraft.election_timeout` (1000 мс), `heartbeat_interval` (100 мс) | одинаковые; увеличить для медленной сети |

Если в `shared_preload_libraries` уже что-то есть, допишите pgraft через запятую.
Обмен между узлами не шифруется: порт 7001 откройте только узлам кластера.

### Как пользоваться

1. Настроить все узлы и перезапустить PostgreSQL.
2. На каждом узле в нужной базе выполнить `CREATE EXTENSION pgraft;`.
3. Через несколько секунд проверить лидера.

Записывать в хранилище и менять состав узлов можно только на лидере.

### Примеры

```sql
CREATE EXTENSION pgraft;
SELECT pgraft.is_leader();
SELECT * FROM pgraft.get_cluster_status();
SELECT * FROM pgraft.get_nodes();
```

Хранилище (запись на лидере, чтение на любом узле):

```sql
SELECT pgraft.kv_put('config/mode', 'normal');
SELECT pgraft.kv_get('config/mode');
SELECT pgraft.kv_delete('config/mode');
```

Добавить и убрать узел, на лидере:

```sql
SELECT pgraft.add_node(4, 'АДРЕС4', 7001);
SELECT pgraft.remove_node(4);
```

Проверка лидера для балансировщика или скрипта:

```bash
runuser -u postgres -- psql -Atc 'SELECT pgraft.is_leader()'
```

### Быстрые команды

| Задача | Команда SQL |
|---|---|
| я лидер? | `SELECT pgraft.is_leader();` |
| номер лидера | `SELECT pgraft.get_leader();` |
| состояние кластера | `SELECT * FROM pgraft.get_cluster_status();` |
| узлы | `SELECT * FROM pgraft.get_nodes();` |
| ключи хранилища | `SELECT pgraft.kv_list_keys();` |
| журнал Raft | `SELECT * FROM pgraft.log_get_stats();` |
| отставание узлов | `SELECT * FROM pgraft.log_get_replication_status();` |
| обновить с 1.0 | `ALTER EXTENSION pgraft UPDATE TO '2.0';` |

### Что проверено

Имена параметров и функций сверены с файлами расширения и описанием автора.
Кластер из нескольких узлов не поднимался.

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
~/aflinux/git/RPM/build-gear.sh pgraft
VARIANTS="postgresql18" ~/aflinux/git/RPM/build-gear.sh pgraft   # только один вариант
```

Для каждого варианта `build-gear.sh` ставит на HEAD тег
`<вариант>-<Version>-<Release>` (`gear-create-tag -s pgver=...`), собирает
его в hasher `~/hasher_p11` и кладёт rpm в
`~/aflinux/repo/x86_64/RPMS.aflinux`, src.rpm в
`~/aflinux/repo/srpm`. Вариант Postgres Pro собирается с
`~/apt/apt.conf.p11-pgpro.x86_64` (p11 + repo.postgrespro.ru/1c/1c-18). Если
тег варианта уже стоит на другом коммите, поднимите `Release`.

Вручную один вариант:

```bash
cd ~/aflinux/git/RPM/pgraft
gear-create-tag -n postgresql18-1.0.0-alt2 -s pgver=postgresql18
gear -t postgresql18-1.0.0-alt2 --hasher -- hsh --apt-config=$HOME/apt/apt.conf.p11.x86_64 --no-sisyphus-check ~/hasher_p11
```

## Обновление

Версии: `Version` = версия апстрима, `Release: alt<N>`; новая версия
апстрима: N = 1, правка только spec или патча: N+1 и запись в `%changelog`.

### Скриптом

```bash
cd ~/aflinux/git/RPM/pgraft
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

