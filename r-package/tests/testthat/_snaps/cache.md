# messages are formatted correctly

    Code
      definir_pasta_cache(path = NULL)
    Message <geocodebr_cache_dir>
      i Definido como pasta de cache '<path_to_default_dir>'.

# behaves correctly

    Code
      listar_dados_cache(print_tree = TRUE)
    Output
      <path_to_cache_dir>
      +-- hello.parquet
      \-- oie.parquet

# deletar_pasta_cache apaga a pasta padrao inteira

    Code
      res <- deletar_pasta_cache()
    Message <geocodebr_message_removed_cache_dir>
      v Deletada a pasta de cache que se encontrava em '<pasta>'.

# deletar_pasta_cache mantem os arquivos do usuario numa pasta escolhida por ele

    Code
      res <- deletar_pasta_cache()
    Message <geocodebr_message_removed_release_dirs>
      v Apagados os dados do CNEFE que estavam em '<pasta>'. i A pasta foi mantida, assim como qualquer outro arquivo dentro dela.

---

    Code
      deletar_pasta_cache()
    Message <geocodebr_message_no_release_dirs>
      i Nenhuma subpasta de dados do geocodebr (geocodebr_data_release_*) foi encontrada em '<pasta>'. Nada foi apagado.

