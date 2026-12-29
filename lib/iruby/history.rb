module IRuby
  In, Out = [nil], [nil]

  module History
    RECENT_OUTPUTS = [nil, nil, nil]
    private_constant :RECENT_OUTPUTS

    def eval(code, store_history)
      b = eval_binding

      b.local_variable_set(:_ih, In)  unless b.local_variable_defined?(:_ih)
      b.local_variable_set(:_oh, Out) unless b.local_variable_defined?(:_oh)

      return super unless store_history

      # TODO Add IRuby.cache_size which controls the size of the Out array
      # and sets the oldest entries and _<n> variables to nil.
      begin
        out = super
      ensure
        b.local_variable_set("_o#{Out.size}", out)
        b.local_variable_set("_i#{In.size}", code)

        Out << out
        In << code

        b.local_variable_set(:_iii, In[-3])
        b.local_variable_set(:_ii,  In[-2])
        b.local_variable_set(:_i,   In[-1])
      end

      # Failed cells occupy a numbered slot without replacing previous results.
      RECENT_OUTPUTS.shift
      RECENT_OUTPUTS << out
      b.local_variable_set(:___, RECENT_OUTPUTS[0])
      b.local_variable_set(:__,  RECENT_OUTPUTS[1])
      b.local_variable_set(:_,   RECENT_OUTPUTS[2])
      out
    end
  end
end
