require "image_processing/mini_magick"

# Turns hand-made recipe photos dropped in an inbox folder (e.g. "cwm-001 (1).png") into
# 700x700 JPGs at SimpleRecipeImages.path_for. Used by `bin/rails recipes:import_images`.
class RecipeImageImporter
  SIZE = 700
  QUALITY = 82
  EXTENSIONS = %w[.png .jpg .jpeg .webp].freeze

  def self.id_from(filename)
    filename[/cwm-\d{3}(?!\d)/i]&.downcase
  end

  def initialize(inbox:, known_ids:, dir: SimpleRecipeImages::DIR)
    @inbox = Pathname(inbox)
    @known_ids = known_ids
    @dir = Pathname(dir)
  end

  def call
    imported = []
    skipped = []
    latest_files(skipped).each do |id, file|
      convert(file, SimpleRecipeImages.path_for(id, dir: @dir))
      imported << id
    rescue MiniMagick::Error, ImageProcessing::Error
      skipped << [file.basename.to_s, "could not read image (re-download it)"]
    end
    { imported: imported.sort, skipped: skipped, missing: missing }
  end

  private

  # One file per recipe id; if a recipe was downloaded twice, the newest file wins.
  def latest_files(skipped)
    files = @inbox.directory? ? @inbox.children.select(&:file?).sort_by(&:mtime) : []
    files.each_with_object({}) do |file, by_id|
      id = self.class.id_from(file.basename.to_s)
      if !EXTENSIONS.include?(file.extname.downcase) then skipped << [file.basename.to_s, "not an image"]
      elsif !@known_ids.include?(id) then skipped << [file.basename.to_s, "unknown recipe id"]
      else by_id[id] = file
      end
    end
  end

  def convert(source, destination)
    FileUtils.mkdir_p(@dir)
    ImageProcessing::MiniMagick.source(source.to_s)
                               .resize_to_fill(SIZE, SIZE, gravity: "center")
                               .convert("jpg")
                               .saver(quality: QUALITY, strip: true)
                               .call(destination: destination.to_s)
  end

  def missing
    @known_ids.reject { SimpleRecipeImages.path_for(_1, dir: @dir).file? }
  end
end
