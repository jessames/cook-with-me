# Turns away oversized voice clips before Rails reads the body. A controller check is too late:
# parameters are already parsed by then.
class UploadSizeLimit
  # The 5 MB clip limit plus room for the multipart wrapping; the controller checks the exact size.
  MAX_REQUEST_BYTES = (5 * 1024 * 1024) + (64 * 1024)

  def initialize(app)
    @app = app
  end

  def call(env)
    if env["PATH_INFO"].start_with?("/transcriptions") && env["CONTENT_LENGTH"].to_i > MAX_REQUEST_BYTES
      return [413, { "content-type" => "text/plain" }, []]
    end

    @app.call(env)
  end
end
