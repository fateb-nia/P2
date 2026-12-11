# Parte comum (dev e producao): so a pasta public/ e servida; todo pedido vai para o index.php.
root /var/www/html/public;
index index.php;

client_max_body_size 4m;   # capa ate 2 MB + margem (igual ao post_max_size do PHP)
charset utf-8;

# Erros gerados pelo proprio nginx tambem saem no formato da API (o app espera JSON).
error_page 413 = @erro_413;
error_page 502 503 504 = @erro_indisponivel;

location @erro_413 {
    default_type application/json;
    return 413 '{"sucesso":false,"mensagem":"Arquivo muito grande. A capa deve ter no máximo 2 MB."}';
}

location @erro_indisponivel {
    default_type application/json;
    return 503 '{"sucesso":false,"mensagem":"Serviço temporariamente indisponível. Tente novamente em instantes."}';
}

# Arquivos ocultos (.env, .git, .htaccess) nunca.
location ~ /\. {
    deny all;
    return 404;
}

location / {
    try_files $uri /index.php$is_args$args;
}

# So o index.php executa; qualquer outro .php e tratado como arquivo inexistente.
location = /index.php {
    fastcgi_pass api:9000;
    fastcgi_index index.php;
    include fastcgi_params;
    fastcgi_param SCRIPT_FILENAME $document_root/index.php;
    fastcgi_param DOCUMENT_ROOT $document_root;
    fastcgi_param HTTPS $https if_not_empty;
    fastcgi_read_timeout 60s;
}

location ~ \.php$ {
    return 404;
}
