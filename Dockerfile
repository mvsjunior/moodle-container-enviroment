FROM debian:bookworm-slim

ARG DEBIAN_FRONTEND=noninteractive
ARG UID=33
ARG GID=33

# Moodle
ARG MOODLE_VERSION=5.1.3
ARG MOODLE_BRANCH=stable501
# (Opcional) você pode fixar SHA256 do zip se quiser garantir integridade
# ARG MOODLE_SHA256=xxxx

ENV APACHE_RUN_USER=www-data \
    APACHE_RUN_GROUP=www-data \
    MOODLE_DIR=/var/www/html \
    MOODLEDATA_DIR=/moodledata

# Dependências + Apache + PHP 8.2 (Debian bookworm)
RUN apt-get update \
 && apt-get upgrade -y \
 && apt-get install -y --no-install-recommends \
      ca-certificates curl wget unzip \
      apache2 \
      # PHP base
      php php-cli libapache2-mod-php \
      # Extensões exigidas/recomendadas pelo Moodle 5.1
      php-curl php-gd php-intl php-mbstring php-xml php-zip php-soap php-ldap \
      php-mysql php-pgsql \
      php-opcache \
      # utilitários úteis
      tzdata \
 && rm -rf /var/lib/apt/lists/*

# Composer
COPY --from=composer:2 /usr/bin/composer /usr/bin/composer


# Ajustes de PHP recomendados para Moodle
# - max_input_vars >= 5000 (Moodle 5.1)
# - valores de upload/POST/memória/timeout (ajuste conforme sua realidade)
RUN mkdir -p /etc/php/8.2/apache2/conf.d \
 && printf "max_input_vars=5000\n\
memory_limit=512M\n\
upload_max_filesize=128M\n\
post_max_size=128M\n\
max_execution_time=300\n\
max_input_time=300\n\
opcache.enable=1\n\
opcache.enable_cli=1\n\
opcache.memory_consumption=192\n\
opcache.interned_strings_buffer=16\n\
opcache.max_accelerated_files=20000\n\
opcache.revalidate_freq=60\n" \
 > /etc/php/8.2/apache2/conf.d/99-moodle.ini

# Apache modules
RUN a2enmod rewrite headers env expires mime setenvif remoteip \
 && rm -f /etc/apache2/sites-enabled/000-default.conf

# Seu vhost (mantive como você já faz)
COPY apache/vhost.conf /etc/apache2/sites-available/000-default.conf
RUN a2ensite 000-default.conf

# Diretórios e permissões
RUN mkdir -p "${MOODLEDATA_DIR}" "${MOODLE_DIR}" \
 && chown -R www-data:www-data /var/www "${MOODLEDATA_DIR}" \
 && chmod 0770 "${MOODLEDATA_DIR}"

# Baixa e instala o Moodle no docroot
WORKDIR /tmp
RUN wget -O moodle.zip "https://download.moodle.org/download.php/direct/${MOODLE_BRANCH}/moodle-${MOODLE_VERSION}.zip" \
 && unzip moodle.zip \
 && rm -f moodle.zip \
 && rm -rf "${MOODLE_DIR:?}/"* \
 && mv /tmp/moodle/* "${MOODLE_DIR}/" \
 && chown -R www-data:www-data "${MOODLE_DIR}"

# Usuário/grupo opcional (se você realmente precisa mapear UID/GID)
# Por padrão, Apache roda como www-data (33). Se você passar UID/GID diferentes no build,
# isso cria um usuário auxiliar, mas NÃO muda o usuário do Apache.
RUN (getent group "${GID}" || groupadd -g "${GID}" appgroup) \
 && (id -u "${UID}" >/dev/null 2>&1 || useradd -u "${UID}" -g "${GID}" -s /bin/sh appuser)

WORKDIR /var/www/html

RUN composer install --no-dev --classmap-authoritative

EXPOSE 80

CMD ["/usr/sbin/apache2ctl", "-D", "FOREGROUND"]

