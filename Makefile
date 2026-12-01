# Atalhos opcionais. Usuarios de Windows podem usar direto os comandos "docker compose" do README.
DEV = docker compose -f docker-compose.yml -f docker-compose.dev.yml

.PHONY: local prod logs ps down reset tools backup

local:
	$(DEV) --profile dev up -d --build

prod:
	docker compose up -d --build

logs:
	docker compose logs -f --tail=100

ps:
	docker compose ps

down:
	docker compose down

# ATENCAO: apaga banco e anexos dos volumes.
reset:
	docker compose down -v

tools:
	docker compose --profile tools up -d phpmyadmin

backup:
	mkdir -p backups
	docker compose exec -T db sh -c 'mysqldump -uroot -p"$$MYSQL_ROOT_PASSWORD" --databases "$$MYSQL_DATABASE"' > backups/banco.sql
	docker compose exec -T app tar czf - -C /var/www/html/app uploads > backups/uploads.tar.gz
