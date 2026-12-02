# Conferência das ameaçadas para o artigo conjunto (ver notas/artigo-marcadores.md).
#
# 1. Casamento da Portaria MMA 1.704/2026 com a lista do painel: táxons da
#    Portaria que não casam pelo nome (grafia, gênero).
# 2. Ameaçadas "sem DNA" e "a verificar": checagem assistida
#    (scripts/confere_amostra.R com AMOSTRA/SAIDA/BOLD_PARQUET) e julgamento em
#    validacao/marcadores/ameacadas_sem_dna_julgamento.csv. As que têm DNA sob
#    outro nome entram com os marcadores desse nome (GenBank; no BOLD não há).
# 3. Subespécies: espécie que só entra por subespécie listada fica num grupo à
#    parte (validacao/marcadores/ameacadas_subespecies.csv: quase nenhuma
#    subespécie tem sequência própria).
#
# Uso (depois de scripts/marcadores.R e scripts/marcadores_bold.R):
#   Rscript scripts/confere_ameacadas.R
# Saída: validacao/marcadores/ameacadas.csv (uma linha por ameaçada) e a tabela das camadas.

source("R/utils.R")
source("R/genbank.R")
source("R/marcadores.R")

MARC <- c("12S", "16S", "COI", "cytb")
cob <- ler_csv("data/cobertura.csv")
mar <- ler_csv("data/marcadores.csv")
jul <- ler_csv("validacao/marcadores/ameacadas_sem_dna_julgamento.csv")

# 1. Táxons da Portaria fora do painel, casados à mão (conferir):
#    grafia (Leposternon maximus -> maximum) e gênero (Anisolepis -> Urostrophus,
#    mesma autoria, Wiegmann 1834, e mesma UF). Ficam de fora: Bokermannohyla
#    napolii (sinônimo de B. ravida no painel), Trinomys minor (no GenBank como
#    T. albispinus minor) e Platyrinchus niveigularis (sem espécie no painel).
CASADOS <- c("Leposternon maximum" = "EN", "Urostrophus undulatus" = "VU")

am <- cob |>
  mutate(categoria_ameaca = if_else(especie %in% names(CASADOS), CASADOS[especie], categoria_ameaca),
         fonte_ameaca = if_else(especie %in% names(CASADOS), "Portaria MMA 1.704/2026", fonte_ameaca)) |>
  filter(fonte_ameaca == "Portaria MMA 1.704/2026", str_detect(categoria_ameaca, "^(CR|EN|VU)")) |>
  mutate(nivel = if_else(str_detect(categoria_ameaca, "ssp"), "só subespécie", "espécie"),
         casado_a_mao = especie %in% names(CASADOS)) |>
  select(grupo, especie, categoria_ameaca, nivel, casado_a_mao, situacao)

# 2. Situação conferida e marcadores dos nomes alternativos
am <- am |>
  left_join(select(jul, especie, situacao_correta, nome_no_banco), by = "especie") |>
  mutate(situacao_conferida = coalesce(situacao_correta, situacao)) |>
  select(-situacao_correta)

alt <- am |> filter(situacao != "com DNA", situacao_conferida == "com DNA")
alt_m <- map_dfr(seq_len(nrow(alt)), function(i) {
  ids <- ncbi_ids(paste0('"', alt$nome_no_banco[i], '"[Organism] AND (', FILTRO, ")"))
  r <- if (length(ids)) ncbi_resumo(ids) else tibble(titulo = character(), pais_resumo = character())
  m <- classifica_titulo(r$titulo)
  br <- str_detect(coalesce(r$pais_resumo, ""), "^Brazil")
  tibble(especie = alt$especie[i],
         !!!setNames(map(MARC, \(k) sum(m[[k]])), paste0("n_tot_", MARC)),
         !!!setNames(map(MARC, \(k) sum(m[[k]] & br)), paste0("n_tot_br_", MARC)))
})

m <- bind_rows(mar |> select(especie, starts_with("n_tot_")), alt_m)
am <- am |>
  left_join(m, by = "especie") |>
  mutate(across(starts_with("n_tot_"), \(x) coalesce(x, 0L)),
         c1 = situacao_conferida == "com DNA",
         c2 = if_any(all_of(paste0("n_tot_", MARC)), \(x) x > 0),
         c3 = if_any(all_of(paste0("n_tot_br_", MARC)), \(x) x > 0),
         duvida = situacao_conferida == "a verificar")
gravar_csv(am |> select(-starts_with("n_tot_")), "validacao/marcadores/ameacadas.csv")

# 3. Camadas: como estava, conferida (pior caso: as "a verificar" que sobram
# contam como sem DNA) e melhor caso (contam como tendo tudo).
pct <- \(x, n) sprintf("%.1f", 100 * x / n)
camadas <- function(d, rotulo) {
  n <- nrow(d)
  tibble(recorte = rotulo, especies = n, a_verificar = sum(d$duvida),
         c1 = pct(sum(d$c1), n), c2 = pct(sum(d$c2), n), c3 = pct(sum(d$c3), n),
         c1_melhor = pct(sum(d$c1 | d$duvida), n), c2_melhor = pct(sum(d$c2 | d$duvida), n),
         c3_melhor = pct(sum(d$c3 | d$duvida), n))
}
antes <- am |> filter(!casado_a_mao) |>
  mutate(c1 = situacao == "com DNA", c2 = c2 & c1, c3 = c3 & c1, duvida = situacao == "a verificar")
tab <- bind_rows(
  camadas(antes, "como estava (513, sem conferir)"),
  camadas(am, "todas, conferidas"),
  camadas(filter(am, nivel == "espécie"), "espécie listada"),
  camadas(filter(am, nivel == "só subespécie"), "só subespécie listada"),
  map_dfr(split(filter(am, nivel == "espécie"), ~grupo), \(d) camadas(d, paste0("espécie listada: ", d$grupo[1])))
)
print(as.data.frame(tab))
msg("A verificar que sobram: ", paste(am$especie[am$duvida], collapse = ", "))
