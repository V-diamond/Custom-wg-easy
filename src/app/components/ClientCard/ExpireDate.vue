<template>
  <div class="block text-xs text-gray-500 dark:text-neutral-400">
    <span
      class="inline-flex items-center rounded-full px-2 py-0.5 font-medium"
      :class="statusClass"
    >
      {{ statusText }}
    </span>
    <span v-if="expireDateText" class="ml-2 inline-block">{{ expireDateText }}</span>
  </div>
</template>

<script setup lang="ts">
const props = defineProps<{ client: LocalClient }>();

const { t, locale } = useI18n();

const oneDayMs = 24 * 60 * 60 * 1000;

const expirationDate = computed(() => {
  if (props.client.expiresAt === null) {
    return null;
  }

  return new Date(props.client.expiresAt);
});

const daysLeft = computed(() => {
  if (!expirationDate.value) {
    return null;
  }

  const diffMs = expirationDate.value.getTime() - Date.now();
  return Math.ceil(diffMs / oneDayMs);
});

const statusText = computed(() => {
  if (expirationDate.value === null) {
    return t('client.permanent');
  }

  if ((daysLeft.value ?? 0) < 0) {
    return 'Expired';
  }

  if ((daysLeft.value ?? 0) === 0) {
    return 'Today';
  }

  if ((daysLeft.value ?? 0) === 1) {
    return '1 day left';
  }

  return `${daysLeft.value} days left`;
});

const statusClass = computed(() => {
  if (expirationDate.value === null) {
    return 'bg-emerald-100 text-emerald-700 dark:bg-emerald-900/30 dark:text-emerald-300';
  }

  if ((daysLeft.value ?? 0) < 0) {
    return 'bg-rose-100 text-rose-700 dark:bg-rose-900/30 dark:text-rose-300';
  }

  if ((daysLeft.value ?? 0) <= 3) {
    return 'bg-amber-100 text-amber-700 dark:bg-amber-900/30 dark:text-amber-300';
  }

  return 'bg-sky-100 text-sky-700 dark:bg-sky-900/30 dark:text-sky-300';
});

const expireDateText = computed(() => {
  if (expirationDate.value === null) {
    return '';
  }

  return expirationDate.value.toLocaleDateString(locale.value, {
    year: 'numeric',
    month: 'long',
    day: 'numeric',
  });
});
</script>
