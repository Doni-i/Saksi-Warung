FROM php:8.4-apache

RUN docker-php-ext-install mysqli && docker-php-ext-enable mysqli

COPY docker/000-default.conf /etc/apache2/sites-available/000-default.conf

RUN printf 'date.timezone=Asia/Jakarta\nsession.gc_maxlifetime=7200\n' > /usr/local/etc/php/conf.d/zz-app.ini

WORKDIR /var/www/html
