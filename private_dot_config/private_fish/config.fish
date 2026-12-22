# plugins ----------------------------------------------------------------------
# curl -sL https://raw.githubusercontent.com/jorgebucaran/fisher/main/functions/fisher.fish | source
# fisher install jorgebucaran/fisher
# fisher install jethrokuan/fzf

# settings ---------------------------------------------------------------------
set fish_greeting
set -U FZF_LEGACY_KEYBINDINGS 0

# editors ----------------------------------------------------------------------
set -gx VISUAL nvim
set -gx EDITOR nvim

# paths ------------------------------------------------------------------------
fish_add_path $HOME/.cargo/bin
fish_add_path $HOME/.local/bin
fish_add_path $HOME/.cache/.bun/bin

# aliases ----------------------------------------------------------------------
alias cb 'xsel -b'
alias lg lazygit
alias l 'eza -lagh --git'
alias ll 'eza -lgh --git'
alias :q exit
alias :e code
alias qr 'qrencode -t utf8'
alias vsc 'code .'
alias nv 'uv run nvim'
alias ontime 'docker run --rm -d --name=ontime -p 4001:4001 -e TZ=Europe/London getontime/ontime'
alias esphome 'docker run --rm -it --name esphome -P -v $HOME/esphome:/config ghcr.io/esphome/esphome'
alias codefind 'uvx semble[mcp] search -k1 --include-text-files'
alias sysupdate 'paru -Syuu --noconfirm'
alias .. 'cd ..'
alias ... 'cd ../..'
alias .... 'cd ../../..'
alias ..... 'cd ../../../..'

# misc functions
function far -a from -a to
    for p in (rg $from --ignore-vcs -l)
        echo $p
        sed -i "s/$from/$to/g" $p
    end
end

# monitors ---------------------------------------------------------------------
function brightness -a value
    ddcutil setvcp 10 $value -d 1
    ddcutil setvcp 10 $value -d 2
end

function theme -a image
    uvx --from=pywal wal -q -i $image
    swww img --transition-type=fade --transition-fps=120 --transition-duration=1 $image
end

# docker / helm ----------------------------------------------------------------
function docker-vars -a name
    docker exec -t $name env | sort
end

function docker-port -a name -a port
  echo $name".docker.localhost:"$(docker port $name $port | head -n1 | cut -d: -f2)
end

alias ks 'kubectl run --rm -it --image alpine tmp-alpine'  # drop a shell on the cluster
alias kc 'kubectl config use-context'
alias kl 'kubectl config get-contexts'
alias kd 'kubectl describe'

function ksec -a secret --wraps "kubectl get secret"
    kubectl get secrets/$secret -o json | jq "{name: .metadata.name,data: .data|map_values(@base64d)}"
end

function kn -a namespace --wraps "kubectl get namespace"
    kubectl config set-context --current --namespace=$namespace
end

# tooling management -----------------------------------------------------------
mise activate fish | source

# zola -------------------------------------------------------------------------
function zola
    docker run --rm -it -u $(id -u):$(id -g) -v $PWD:/app --workdir /app --name zola -p 1111:1111 ghcr.io/getzola/zola:v0.17.1 $argv
end

# python -----------------------------------------------------------------------
function venv
    if test -d venv
        source venv/bin/activate.fish
    else
        source .venv/bin/activate.fish
    end
end

function pyclean
    # remove all instances of __pycache__ and egg-info, skip the .venv
    find . -type d -name __pycache__ | grep -Ev '^\./\.venv' | xargs rm -r
    find . -type d -name '*egg-info*' | grep -Ev '^\./\.venv' | xargs rm -r
end

# prompt -----------------------------------------------------------------------
zoxide init fish | source
atuin gen-completions --shell fish | source
atuin init fish --disable-up-arrow | source
starship init fish | source
starship config git_metrics.disabled false
starship config kubernetes.disabled false

# marimo / appsmith ------------------------------------------------------------
function notebook --description "marimo notebook with local venv via uv, rooted at a target dir"
    set -l dir (pwd)
    if test (count $argv) -gt 0
        if test -d $argv[1]
            set dir (realpath $argv[1])
            set -e argv[1]
        else if test -f $argv[1]
            set dir (dirname (realpath $argv[1]))
        end
    end

    if not string match -qv -- '-*' $argv
        set argv $argv $dir
    end

    if not test -d "$dir/.venv"
        uv venv "$dir/.venv"
    end

    uv pip install --python "$dir/.venv" -q 'marimo[mcp]'

    "$dir/.venv/bin/marimo" edit --no-token --mcp tools $argv
end

function docker-wait-for -a name
    echo -n "Waiting for $name to become available"
    while [ (docker inspect -f {{.State.Health.Status}} $name) != "healthy" ]
        sleep 1
        echo -n "."
    end
end

function appsmith
    docker run -d -P --rm --name appsmith appsmith/appsmith-ee
    docker-wait-for appsmith
    xdg-open http://localhost:$(docker port appsmith 80 | head -n1 | cut -d: -f2)
end

# postgres ---------------------------------------------------------------------
function pglist
    docker ps | grep -i postgres | cat
end

function pgenv -a name
    set pgport (docker port postgres-$name 5432 | head -n1 | cut -d: -f2)
    set -gx DATABASE_URL "postgres://postgres:postgres@localhost:$pgport/postgres?sslmode=disable"
    echo $DATABASE_URL
end

function pgstart -a name image
    docker run --rm -d -P --name postgres-$name \
        -e POSTGRES_PASSWORD=postgres \
        (if test -n "$image"; echo $image; else if set -q POSTGRES_IMAGE; echo $POSTGRES_IMAGE; else; echo postgres:17-alpine; end) \
        postgres \
        -c shared_preload_libraries=pg_stat_statements \
        -c pg_stat_statements.track=all \
        -c fsync=off \
        -c full_page_writes=off \
        -c synchronous_commit=off \
        -c bgwriter_lru_maxpages=0 \
        -c jit=off

    pgenv $name
end

function pgstart-inmemory -a name
    docker run --rm -d -P --name postgres-$name \
        --tmpfs /var/lib/postgresql/data \
        -e PGDATA=/var/lib/postgresql/data \
        -e POSTGRES_PASSWORD=postgres \
        (if set -q POSTGRES_IMAGE; echo $POSTGRES_IMAGE; else; echo postgres:17-alpine; end) \
        -c shared_preload_libraries=pg_stat_statements \
        -c pg_stat_statements.track=all \
        -c fsync=off \
        -c full_page_writes=off \
        -c synchronous_commit=off \
        -c bgwriter_lru_maxpages=0 \
        -c jit=off

    pgenv $name
end

function pgstop -a name
    docker stop postgres-$name
    set -u DATABASE_URL
end

function pgshell -a name
    docker exec -it postgres-$name psql -Upostgres -h127.0.0.1
end

function pgcli -a name
    set pgport (docker port postgres-$name 5432 | head -n1 | cut -d: -f2)
    uvx --with psycopg_binary pgcli "postgres://postgres:postgres@localhost:$pgport/postgres?sslmode=disable"
end

# redis ------------------------------------------------------------------------
function rdlist
    docker ps | grep -i redis | cat
end

function rdenv -a name
    set rdport (docker port redis-$name 6379 | head -n1 | cut -d: -f2)
    set -gx REDIS_URL "redis://localhost:$rdport"
    echo $REDIS_URL
end

function rdstart -a name
    # start redis and disable persistance
    docker run --rm -d -P --name redis-$name redis:alpine
    docker exec redis-$name redis-cli config set save "" > /dev/null
    docker exec redis-$name redis-cli config set appendonly no > /dev/null
    rdenv $name
end

function rdstop -a name
    docker stop redis-$name
    set -u REDIS_URL
end

function rdshell -a name
    docker exec -it redis-$name redis-cli
end

function rdcli -a name
    set rdport (docker port redis-$name 6379 | head -n1 | cut -d: -f2)
    uvx iredis --url "redis://localhost:$rdport"
end

# rmq --------------------------------------------------------------------------
function rmqlist
    docker ps | grep -i rmq | cat
end

function rmqenv -a name
    # display the http port
    set rmqport (docker port rmq-$name 15672 | head -n1 | cut -d: -f2)
    echo "http://localhost:$rmqport/"

    # and the amqp port, whilst also setting it as AMQP_URL
    set rmqport (docker port rmq-$name 15675 | head -n1 | cut -d: -f2)
    set -gx MQTT_URL "ws://guest:guest@localhost:$rmqport/ws"
    echo $MQTT_URL

    # and the amqp port, whilst also setting it as AMQP_URL
    set rmqport (docker port rmq-$name 5672 | head -n1 | cut -d: -f2)
    set -gx AMQP_URL "amqp://guest:guest@localhost:$rmqport"
    echo $AMQP_URL

end

function rmqstart -a name
    docker run --rm -d -P -p :15675 --name rmq-$name rabbitmq:3-management-alpine
    sleep 3  # wait otherwise the next command running too early shuts rmq down
    docker exec rmq-$name ash -c 'rabbitmq-plugins enable rabbitmq_web_mqtt'
    rmqenv $name
end

function rmqstop -a name
    docker stop rmq-$name
    set -u AMQP_URL
end

function rmqshell -a name
    docker exec -it rmq-$name ash
end

# s3 (rustfs) ------------------------------------------------------------------
function s3list
    docker ps | grep -iE 's3|rustfs' | cat
end

function s3env -a name
    set s3port (docker port s3-$name 9000 | head -n1 | cut -d: -f2)
    set consoleport (docker port s3-$name 9001 | head -n1 | cut -d: -f2)

    set -gx AWS_ENDPOINT_URL "http://localhost:$s3port"
    set -gx AWS_ENDPOINT_URL_S3 "http://localhost:$s3port"
    set -gx S3_ENDPOINT "http://localhost:$s3port"
    set -gx S3_ENDPOINT_URL "http://localhost:$s3port"
    set -gx AWS_ACCESS_KEY_ID "admin"
    set -gx AWS_SECRET_ACCESS_KEY "admin"
    set -gx AWS_REGION "us-east-1"
    set -gx AWS_DEFAULT_REGION "us-east-1"

    echo "S3 API:  $AWS_ENDPOINT_URL"
    if test -n "$consoleport"
        echo "Console: http://localhost:$consoleport/rustfs/console/"
    end
end

function s3start -a name image
    docker run --rm -d -P --name s3-$name \
        -e RUSTFS_ACCESS_KEY=admin \
        -e RUSTFS_SECRET_KEY=admin \
        -e RUSTFS_CONSOLE_ENABLE=true \
        (if test -n "$image"; echo $image; else if set -q RUSTFS_IMAGE; echo $RUSTFS_IMAGE; else; echo rustfs/rustfs:latest; end)

    s3env $name
end

function s3start-inmemory -a name
    docker run --rm -d -P --name s3-$name \
        --tmpfs /data:uid=10001,gid=10001 \
        -e RUSTFS_VOLUMES=/data \
        -e RUSTFS_ACCESS_KEY=admin \
        -e RUSTFS_SECRET_KEY=admin \
        -e RUSTFS_CONSOLE_ENABLE=true \
        (if set -q RUSTFS_IMAGE; echo $RUSTFS_IMAGE; else; echo rustfs/rustfs:latest; end)

    s3env $name
end

function s3stop -a name
    docker stop s3-$name
    set -u AWS_ENDPOINT_URL
    set -u AWS_ENDPOINT_URL_S3
    set -u S3_ENDPOINT
    set -u S3_ENDPOINT_URL
    set -u AWS_ACCESS_KEY_ID
    set -u AWS_SECRET_ACCESS_KEY
    set -u AWS_REGION
    set -u AWS_DEFAULT_REGION
end

function s3shell -a name
    docker exec -it s3-$name sh
end

function s3console -a name
    set consoleport (docker port s3-$name 9001 | head -n1 | cut -d: -f2)
    xdg-open "http://localhost:$consoleport/rustfs/console/"
end

function s3cli -a name
    set -l s3port (docker port s3-$name 9000 | head -n1 | cut -d: -f2)
    set -e argv[1]
    if test (count $argv) -eq 0
        set argv ls
    end
    AWS_ACCESS_KEY_ID=admin AWS_SECRET_ACCESS_KEY=admin AWS_REGION=us-east-1 aws --endpoint-url "http://localhost:$s3port" s3 $argv
end

# machine specific config ------------------------------------------------------
touch $HOME/.secret_stuff
source $HOME/.secret_stuff



fish_add_path ~/.local/bin

# Machine-only settings; not managed by chezmoi.
test -f ~/.config/fish/local.fish; and source ~/.config/fish/local.fish
