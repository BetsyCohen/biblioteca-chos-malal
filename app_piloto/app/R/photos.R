# Guardado de fotos: se reducen y se guardan en FOTOS_DIR; en la base va solo la ruta relativa.
store_photo <- function(cfg, upload, book_id, tipo, orden = NULL, ahora = Sys.time()) {
  if (is.null(upload) || !is.data.frame(upload) || nrow(upload) == 0) return(NULL)
  rel <- file.path(format(ahora, "%Y-%m"), sprintf("%s_%s%s.jpg", book_id, tipo, if (is.null(orden)) "" else paste0("_", orden)))
  dest <- file.path(cfg$fotos_dir, rel); dir.create(dirname(dest), recursive = TRUE, showWarnings = FALSE)
  ok <- FALSE
  if (requireNamespace("magick", quietly = TRUE)) {
    ok <- tryCatch({
      img <- magick::image_read(upload$datapath[1]) |> magick::image_orient() |>
        magick::image_resize(sprintf("%dx%d>", cfg$fotos_max_px, cfg$fotos_max_px))
      magick::image_write(img, dest, format = "jpeg", quality = 80); TRUE
    }, error = function(e) FALSE)
  }
  if (!ok) file.copy(upload$datapath[1], dest, overwrite = TRUE)
  gsub("\\\\", "/", rel)
}
