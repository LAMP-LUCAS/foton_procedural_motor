# frozen_string_literal: true

require_relative '../test_helper'

class FotonProceduralMotorTest < ActiveSupport::TestCase
  test 'TRACKER_NAMES contains 8 trackers' do
    assert_equal 8, FotonProceduralMotor::TRACKER_NAMES.length
  end

  test 'TRACKER_NAMES includes canonical construction trackers' do
    expected = ['Atividade', 'Cenário', 'Cotação', 'Contrato', 'Diário de Obra', 'RFI', 'Change Order', 'Inspeção']
    assert_equal expected, FotonProceduralMotor::TRACKER_NAMES
  end

  test 'GATE_NAMES contains G1-G6' do
    assert_equal %w[G1 G2 G3 G4 G5 G6], FotonProceduralMotor::GATE_NAMES
  end

  test 'ESTADO_PLANO_VALUES matches D1.1' do
    assert_equal %w[PENDENTE EM_REVISAO APROVADO REJEITADO], FotonProceduralMotor::ESTADO_PLANO_VALUES
  end

  test 'ESTADO_ORCAMENTO_VALUES matches D1.1' do
    assert_equal %w[SEM_ORCAMENTO EM_COTACAO COTADO APROVADO EXCEDIDO], FotonProceduralMotor::ESTADO_ORCAMENTO_VALUES
  end

  test 'ESTADO_EXECUCAO_VALUES matches D1.1' do
    assert_equal %w[NAO_INICIADO EM_ANDAMENTO SUSPENSO CONCLUIDO CANCELADO], FotonProceduralMotor::ESTADO_EXECUCAO_VALUES
  end

  test 'trackers_installed? returns true when all trackers exist' do
    FotonProceduralMotor::Setup.auto_install!
    assert FotonProceduralMotor.trackers_installed?
  end

  test 'trackers_installed? returns false when trackers missing' do
    # We can't easily remove trackers, but we can test the method logic
    # by temporarily removing a tracker name from the list
    original = FotonProceduralMotor::TRACKER_NAMES.dup
    begin
      FotonProceduralMotor.send(:remove_const, :TRACKER_NAMES)
      FotonProceduralMotor.const_set(:TRACKER_NAMES, ['Nonexistent Tracker'].freeze)
      assert_not FotonProceduralMotor.trackers_installed?
    ensure
      FotonProceduralMotor.send(:remove_const, :TRACKER_NAMES)
      FotonProceduralMotor.const_set(:TRACKER_NAMES, original.freeze)
    end
  end

  test 'gate_threshold returns 80 for g4 by default' do
    assert_equal 80, FotonProceduralMotor.gate_threshold(:g4)
  end

  test 'gate_threshold returns 15 for g5 by default' do
    assert_equal 15, FotonProceduralMotor.gate_threshold(:g5)
  end
end
