require 'json'
require 'timeout'

# The catalog was exported from the native server without invoking any tools.
# Refresh it when the native MCP protocol or tool descriptors change.
catalog = JSON.parse(File.read(File.join(__dir__, 'catalog.json')))
app = ENV['JARVISA_APP_PATH']
binary = File.join('Contents', 'MacOS', 'JarvisaControl')
if app.nil? || app.empty?
  app = '/Applications/Jarvisa Control.app'
  unless File.executable?(File.join(app, binary))
    app = File.join(Dir.home, 'Applications', 'Jarvisa Control.app')
  end
end
executable = File.join(app, binary)
STDOUT.sync = true
Signal.trap('TERM') { exit }

class NativeStartupError < StandardError; end

def reply(id, **body)
  STDOUT.puts(JSON.generate({jsonrpc: '2.0', id: id}.merge(body)))
end

def error(id, code, message)
  reply(id, error: {code: code, message: message})
end

def reap(pid)
  Timeout.timeout(3) { Process.wait(pid) }
rescue Timeout::Error
  Process.kill('KILL', pid)
  Process.wait(pid)
end

def relay(executable, handshake, initialized, first_call)
  child_input, to_child = IO.pipe
  from_child, child_output = IO.pipe
  begin
    pid = Process.spawn(executable, '--mcp', in: child_input, out: child_output)
    child_input.close
    child_output.close
    to_child.sync = true
    to_child.write(handshake)
    response = Timeout.timeout(8) { from_child.gets }
    unless response && JSON.parse(response).key?('result')
      raise NativeStartupError, 'The native server did not initialize'
    end
  rescue SystemCallError, Timeout::Error, JSON::ParserError => failure
    raise NativeStartupError, failure.message
  end
  to_child.write(initialized) if initialized
  to_child.write(first_call)
  # Preserve the original wire messages (including cancellation) and the same
  # native process for the remainder of the client connection.
  input = Thread.new do
    IO.copy_stream(STDIN, to_child)
  rescue Errno::EPIPE
    # The native server closed its input.
  ensure
    to_child.close
  end
  IO.copy_stream(from_child, STDOUT)
ensure
  input&.kill&.join
  [child_input, to_child, from_child, child_output].compact.each do |pipe|
    pipe.close unless pipe.closed?
  end
  reap(pid) if pid
end

handshake = nil
initialized = nil
STDIN.each_line do |line|
  request = begin
    JSON.parse(line) if line.bytesize <= 1_048_577
  rescue JSON::ParserError
    nil
  end
  unless request.is_a?(Hash)
    error(nil, -32700, 'Invalid JSON request')
    next
  end

  id = request['id']
  method = request['method']
  unless request['jsonrpc'] == '2.0' && method.is_a?(String)
    error(id, -32600, 'Invalid request')
    next
  end
  unless request.key?('id')
    initialized = line if handshake && method == 'notifications/initialized'
    next
  end
  unless id.is_a?(String) || id.is_a?(Numeric)
    error(nil, -32600, 'Invalid request ID')
    next
  end

  params = request['params'].is_a?(Hash) ? request['params'] : {}
  case method
  when 'initialize'
    requested = params['protocolVersion']
    unless requested.is_a?(String)
      error(id, -32602, 'Missing protocolVersion')
      next
    end
    handshake = line
    version = catalog['versions'].include?(requested) ? requested : catalog['versions'].first
    reply(id, result: catalog['initialize'].merge('protocolVersion' => version))
  when 'server/discover'
    error(id, -32601, "Use initialize; supported revisions: #{catalog['versions'].join(', ')}")
  when 'ping'
    reply(id, result: {})
  else
    unless handshake
      error(id, -32000, 'Initialize the MCP connection first')
      next
    end
    case method
    when 'tools/list'
      reply(id, result: {tools: catalog['tools']})
    when 'resources/list'
      reply(id, result: {resources: []})
    when 'resources/templates/list'
      reply(id, result: {resourceTemplates: []})
    when 'prompts/list'
      reply(id, result: {prompts: []})
    when 'tools/call'
      unless catalog['tools'].any? { |tool| tool['name'] == params['name'] }
        error(id, -32602, 'Unknown tool')
        next
      end
      begin
        relay(executable, handshake, initialized, line)
        break
      rescue NativeStartupError => failure
        warn("Jarvisa Control MCP: #{failure.message}")
        error(id, -32603, 'Could not start the native Jarvisa Control server')
      end
    else
      error(id, -32601, 'Method not found')
    end
  end
end
