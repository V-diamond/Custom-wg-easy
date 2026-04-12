<template>
  <BaseDialog :trigger-class="triggerClass">
    <template #trigger>
      <slot />
    </template>
    <template #title>
      {{ $t('client.new') }}
    </template>
    <template #description>
      <div class="flex flex-col">
        <FormTextField id="name" v-model="name" :label="$t('client.name')" />
        <div class="flex flex-col gap-2">
          <FormLabel for="expiryMode">
            {{ $t('client.expireDate') }}
          </FormLabel>
          <div
            id="expiryMode"
            class="flex rounded-lg border border-gray-200 p-1 dark:border-neutral-600"
          >
            <button
              type="button"
              class="flex-1 rounded px-2 py-1 text-xs transition"
              :class="
                expiryMode === 'days'
                  ? 'bg-red-800 text-white'
                  : 'text-gray-600 hover:bg-gray-100 dark:text-neutral-300 dark:hover:bg-neutral-700'
              "
              @click="expiryMode = 'days'"
            >
              Days
            </button>
            <button
              type="button"
              class="flex-1 rounded px-2 py-1 text-xs transition"
              :class="
                expiryMode === 'date'
                  ? 'bg-red-800 text-white'
                  : 'text-gray-600 hover:bg-gray-100 dark:text-neutral-300 dark:hover:bg-neutral-700'
              "
              @click="expiryMode = 'date'"
            >
              Date
            </button>
            <button
              type="button"
              class="flex-1 rounded px-2 py-1 text-xs transition"
              :class="
                expiryMode === 'never'
                  ? 'bg-red-800 text-white'
                  : 'text-gray-600 hover:bg-gray-100 dark:text-neutral-300 dark:hover:bg-neutral-700'
              "
              @click="expiryMode = 'never'"
            >
              {{ $t('client.permanent') }}
            </button>
          </div>

          <div v-if="expiryMode === 'days'" class="flex flex-col gap-2">
            <FormNumberField
              id="expiresInDays"
              v-model="expiresInDays"
              label="Days"
            />
            <p class="text-xs text-gray-500 dark:text-neutral-400">
              Expires on: {{ daysPreviewDate }}
            </p>
          </div>

          <FormDateField
            v-if="expiryMode === 'date'"
            id="expiresAt"
            v-model="expiresAtDate"
            :label="$t('client.expireDate')"
          />
        </div>
      </div>
    </template>
    <template #actions>
      <DialogClose as-child>
        <BaseSecondaryButton>{{ $t('dialog.cancel') }}</BaseSecondaryButton>
      </DialogClose>
      <DialogClose as-child>
        <BasePrimaryButton @click="createClient">
          {{ $t('client.create') }}
        </BasePrimaryButton>
      </DialogClose>
    </template>
  </BaseDialog>
</template>

<script lang="ts" setup>
const name = ref<string>('');
const expiryMode = ref<'days' | 'date' | 'never'>('days');
const expiresInDays = ref<number>(30);
const expiresAtDate = ref<string | null>(null);
const clientsStore = useClientsStore();

const { t } = useI18n();

defineProps<{ triggerClass?: string }>();

function createClient() {
  return _createClient({ name: name.value, expiresAt: resolveExpiresAt() });
}

const _createClient = useSubmit(
  '/api/client',
  {
    method: 'post',
  },
  {
    revert: () => clientsStore.refresh(),
    successMsg: t('client.created'),
  }
);

const daysPreviewDate = computed(() => {
  const expiresAt = buildIsoDateFromDays(expiresInDays.value);
  return new Date(expiresAt).toLocaleDateString();
});

function buildIsoDateFromDays(days: number) {
  const safeDays = Number.isFinite(days) ? Math.max(1, Math.floor(days)) : 1;
  return new Date(Date.now() + safeDays * 24 * 60 * 60 * 1000).toISOString();
}

function resolveExpiresAt() {
  if (expiryMode.value === 'never') {
    return null;
  }

  if (expiryMode.value === 'days') {
    return buildIsoDateFromDays(expiresInDays.value);
  }

  return expiresAtDate.value;
}
</script>
