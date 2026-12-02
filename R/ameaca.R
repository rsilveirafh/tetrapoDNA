# Categoria nacional de ameaça: Portaria MMA nº 1.704/2026 ----------------------
#
# Lista Nacional Oficial das Espécies da Fauna Ameaçadas de Extinção (Anexo I),
# extraída uma vez do PDF por data-raw/mma_portaria_1704_2026.R.
#
# Regras:
# - espécie listada -> categoria da portaria;
# - só subespécie(s) listada(s) -> categoria mais grave + " (ssp.)";
# - nome da portaria diferente do da lista: casa (a) por sinônimo, quando o nome
#   da portaria é sinônimo de uma só espécie da lista (mesma classe), ou (b) pela
#   tabela feita à mão data-raw/mma_portaria_1704_2026_nomes.csv (`parte` = TRUE:
#   o táxon da portaria é só parte da espécie da lista, como uma subespécie);
#   o que não casa sai numa mensagem;
# - não listada, mas com categoria de ameaça (CR/EN/VU) na fonte antiga da lista
#   do grupo -> NA (saiu da lista ou não consta);
# - não listada e com DD/NT/LC na fonte antiga -> mantém (resultado de avaliação),
#   com a fonte antiga.

ORDEM_CAT <- c("EW", "CR (PE)", "CR", "EN", "VU")

# Chamar depois dos sinônimos (CTFB e GBIF), que entram no casamento.
aplica_ameaca_mma2026 <- function(especies, arq = "data-raw/mma_portaria_1704_2026.csv",
                                  arq_nomes = "data-raw/mma_portaria_1704_2026_nomes.csv") {
  if (!file.exists(arq)) {
    msg("  aviso: ", arq, " ausente; mantendo categorias das listas")
    return(especies)
  }
  p <- readr::read_csv(arq, show_col_types = FALSE) |>
    mutate(nivel = if_else(str_count(taxon, " ") >= 2, "ssp", "sp"),
           grav = match(categoria, ORDEM_CAT))
  por_sp <- p |>
    group_by(classe, especie) |>
    summarise(
      cat_sp = categoria[nivel == "sp"][1],
      cat_ssp = categoria[nivel == "ssp"][which.min(grav[nivel == "ssp"])][1],
      .groups = "drop"
    ) |>
    mutate(cat_2026 = coalesce(cat_sp, if_else(is.na(cat_ssp), NA_character_, paste0(cat_ssp, " (ssp.)"))))

  # Nomes da portaria fora da lista: sinônimo de uma só espécie, ou tabela à mão
  fora <- anti_join(por_sp, especies, by = c("classe", "especie"))
  sin <- especies |>
    select(classe, especie_painel = especie, sinonimos) |>
    mutate(nome = strsplit(coalesce(sinonimos, ""), ";")) |>
    unnest(nome) |>
    distinct(classe, nome, especie_painel) |>
    add_count(classe, nome) |>
    filter(n == 1) |>
    transmute(classe, especie = nome, especie_painel, parte = FALSE)
  mao <- if (file.exists(arq_nomes)) {
    readr::read_csv(arq_nomes, show_col_types = FALSE) |>
      transmute(especie = taxon_portaria, especie_painel, parte)
  } else tibble(especie = character(), especie_painel = character(), parte = logical())
  casa <- fora |>
    left_join(sin, by = c("classe", "especie")) |>
    left_join(mao, by = "especie", suffix = c("", "_mao")) |>
    mutate(parte = if_else(is.na(especie_painel), parte_mao, parte),
           especie_painel = coalesce(especie_painel, especie_painel_mao)) |>
    filter(!is.na(especie_painel), !especie_painel %in% por_sp$especie) |>
    mutate(cat_2026 = if_else(parte & !str_detect(cat_2026, "ssp"), paste0(cat_2026, " (ssp.)"), cat_2026))
  sem_par <- setdiff(fora$especie, casa$especie)
  if (length(sem_par)) msg("  Portaria 1.704/2026 sem espécie na lista: ", paste(sem_par, collapse = ", "))
  por_sp <- bind_rows(select(por_sp, classe, especie, cat_2026),
                      casa |> transmute(classe, especie = especie_painel, cat_2026)) |>
    distinct(classe, especie, .keep_all = TRUE)

  x <- especies |>
    left_join(select(por_sp, classe, especie, cat_2026), by = c("classe", "especie"))
  antiga_ameacada <- !is.na(x$categoria_ameaca) & x$categoria_ameaca %in% c("CR", "EN", "VU", "EW", "EX", "RE")
  x |>
    mutate(
      fonte_ameaca = case_when(
        !is.na(cat_2026) ~ "Portaria MMA 1.704/2026",
        antiga_ameacada ~ NA_character_,
        !is.na(categoria_ameaca) ~ fonte_ameaca,
        TRUE ~ NA_character_
      ),
      categoria_ameaca = case_when(
        !is.na(cat_2026) ~ cat_2026,
        antiga_ameacada ~ NA_character_,
        TRUE ~ categoria_ameaca
      )
    ) |>
    select(-cat_2026)
}
