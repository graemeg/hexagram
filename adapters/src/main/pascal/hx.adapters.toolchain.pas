{
  Hexagram — the Blaise IDE
  Copyright (c) 2026 Graeme Geldenhuys
  SPDX-License-Identifier: Apache-2.0 WITH Swift-exception
  Licensed under the Apache License v2.0 with Runtime Library Exception.
  See LICENSE file in the project root for full license terms.
}
{ Where the external tools are, until the settings store (Phase 1) holds
  them: $HEXAGRAM_PASBUILD, else 'pasbuild' on PATH; $HEXAGRAM_BLAISE,
  else $PASBUILD_COMPILER, else 'blaise' on PATH; $HEXAGRAM_DEBUG_ADAPTER,
  else 'pdr-dap' on PATH. }

unit hx.adapters.toolchain;

interface

function DefaultPasBuild(): string;
function DefaultBlaiseCompiler(): string;
function DefaultDebugAdapter(): string;

implementation

uses
  SysUtils;

function DefaultPasBuild(): string;
begin
  Result := GetEnvironmentVariable('HEXAGRAM_PASBUILD');
  if Result = '' then
    Result := 'pasbuild';
end;

function DefaultBlaiseCompiler(): string;
begin
  Result := GetEnvironmentVariable('HEXAGRAM_BLAISE');
  if Result = '' then
    Result := GetEnvironmentVariable('PASBUILD_COMPILER');
  if Result = '' then
    Result := 'blaise';
end;

function DefaultDebugAdapter(): string;
begin
  Result := GetEnvironmentVariable('HEXAGRAM_DEBUG_ADAPTER');
  if Result = '' then
    Result := 'pdr-dap';
end;

end.
